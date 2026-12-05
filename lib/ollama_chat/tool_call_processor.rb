# Processes tool calls from Ollama responses: executes registered tools,
# collects results, and provides a drain interface for the chat loop to
# consume them as follow-up messages.
#
# This class encapsulates the full tool-call lifecycle that was previously
# split between {OllamaChat::FollowChat#handle_tool_calls} (execution)
# and {OllamaChat::ToolCalling#handle_tool_call_results?} (consumption).
class OllamaChat::ToolCallProcessor
  include Ollama::Handlers::Concern
  include Term::ANSIColor
  include OllamaChat::Feedback

  # @return [OllamaChat::Chat] the chat context
  attr_reader :chat

  # The accumulated tool results, keyed by tool name.
  #
  # @return [Hash{String => Array<String>}]
  attr_reader :results

  # @param chat [OllamaChat::Chat] the chat context
  # @param output [IO] the output stream for feedback (default: STDOUT)
  def initialize(chat:, output: STDOUT)
    super(output:)
    @chat     = chat
    @results  = Hash.new { |h, name| h[name] = [] }
    @deny_all = false
  end

  # Processes tool calls from a response, executing each tool and
  # storing the result in the internal results hash.
  #
  # @param response [Ollama::Response] the parsed response
  def handle(response)
    return unless response.message.ask_and_send(:tool_calls)

    if chat.tools_support.off?
      response.message.tool_calls.each do |tool_call|
        name = tool_call.function.name
        @results[name] << JSON(
          error:  'tools_disabled',
          message: 'Tool support is disabled. ' \
                   'Ask the user to re-enable with `/tools on`.'
        )
        chat.log(:warn, 'Tool call ignored: tools disabled',
                 data: { tool: name })
      end
      return
    end
    tools_used = {}

    response.message.tool_calls.each do |tool_call|
      name = tool_call.function.name
      if %r(.*[/:](?<new_name>.+)) =~ name
        msg = "Received namespaced tool call for #{name}, correcting to #{new_name}"
        chat.log(:warn, msg, data: { tool: name, new_name: })
        name = new_name
      end
      unless chat.tool_configured?(name)
        msg = "Error: Unconfigured tool named %s ignored => Skip.\n" % name
        @results[name] << msg
        chat.log(:error, msg, data: { tool: name, reason: :unconfigured })
        next
      end
      unless chat.tool_registered?(name)
        msg = "Error: Unregistered tool named %s ignored => Skip.\n" % name
        @results[name] << msg
        chat.log(:error, msg, data: { tool: name, reason: :unregistered })
        next
      end
      unless chat.tool_enabled?(name)
        msg = "Error: Disabled tool named %s ignored => Skip.\n" % name
        @results[name] << msg
        chat.log(:error, msg, data: { tool: name, reason: :disabled })
        next
      end
      feedback(?\n, output:)
      function  = JSON.pretty_generate(tool_call.function)
      chat.log(:info, "Tool call received", data: { tool: name, function: })
      if @deny_all
        result = JSON(
          message: 'User denied confirmation!',
          resolve: 'User denied all remaining tool calls in this turn. '\
                   'Ask the user for instructions on how to proceed.'
        )
        feedback(?\n)
        feedback(
          ("Execution of tool %s denied by user (deny-all).\n\n" %
           [ bold { name } ]),
          type: :denied
        )
        chat.log(:warn, "Tool execution denied", data: { tool: name, reason: :deny_all })
      else
        start  = Time.now
        confirmed, resolve = confirm_tool(name, function)
        case confirmed
        when :denied
          result = JSON(message: 'User denied confirmation!', resolve:)
          feedback(?\n)
          feedback(
            ("Execution of tool %s denied by user.\n\n" % [ bold { name } ]),
            type: :denied
          )
          chat.log(:warn, "Tool execution denied", data: { tool: name, reason: :denied })
        else
          symbol = confirmed == :implicit ? '☑️ ' : '✅'
          feedback(
            ("\n%s Execution of tool %s confirmed.\n\n" % [ symbol, bold { name } ])
          )
          result = OllamaChat::Tools.registered_tool(name, chat:).execute(tool_call)
          chat.log(:info, "Tool execution confirmed", data: { tool: name, confirmed: })
        end
      end

      @results[name] << result
      data    = nil
      message = begin
                  data = JSON.parse(result)
                  chat.log(:info, "Tool result", data: { result: data })
                  data.to_hash['message'] if data.respond_to?(:to_hash)
                rescue
                  chat.log(:info, "Tool result", data: { result: })
                  nil
                end
      warn =
        begin
          !!data.ask_and_send(:[], 'error') || data.ask_and_send(:[], 'success') == false
        rescue
          false
        end

      es = OllamaChat::TokenEstimator.estimate(result.to_s)

      tools_used[name] = {
        message:,
        warn:     ,
        size:     es.bytes_formatted,
        tokens:   es.tokens_formatted,
        duration: start &&
          Tins::Duration.new(Time.now - start).to_human(style: :abbrev),
      }
    end

    if tools_used.full?
      infobar.reset
      tools_used.each do |name, info|
        feedback_message =
          if info[:message]
            "\n%s %s\n\n" % [ info[:warn] ? '⚠️' : '💡', info[:message] ]
          end
        feedback(<<~EOT.strip)
          🔧 Tool functions #{name} returned result (#{info[:size]}/#{info[:tokens]} in #{info[:duration]}).
          #{feedback_message}
        EOT
        feedback(?\n)
        timeout = chat.tool_function(name).result_display_timeout?
        chat.confirm?(prompt: '⏎  Press any key to continue (%s). ', timeout:)
      end
    end
  end

  # Drains all accumulated results, yielding each entry to the block,
  # then clears the internal storage and resets the deny-all flag
  # (drain is called once per turn, so the flag never leaks across
  # turns).
  #
  # @yield [index, tool_name, content] each result entry
  # @return [true, false] whether any results were present
  def drain(&block)
    @results.each do |tool_name, results|
      results.each_with_index { |content, index|
        block.(index, tool_name, content)
      }
    end.present?
  ensure
    @results.clear
    @deny_all = false
  end

  # Clears all accumulated results without yielding them.
  def clear!
    @results.clear
  end

  private

  # Prompts the user for confirmation on a tool call that requires it.
  # Returns a `[confirmed, resolve]` tuple where `confirmed` is one of
  # `:implicit`, `:explicit`, `:denied` and `resolve` is an optional
  # instruction string for the LLM.
  #
  # @note Pressing `a` (deny-all) sets the internal deny-all flag as a
  #   side effect, causing all remaining tool calls in the current turn
  #   to be auto-denied without prompting. The flag is reset by
  #   {#drain}.
  #
  # @param name [String] the tool name
  # @param function [String] pretty-printed JSON of the tool call
  # @return [Array(Symbol, String?)]
  def confirm_tool(name, function)
    confirmed = :implicit
    resolve   = nil

    1.times do
      if chat.tool_function(name).require_confirmation?
        feedback(
          ("I want to execute tool %s\n%s\n" % [ bold { name }, italic { function }, ]),
          type: :alarm
        )
        prompt  = '❓ Allow ✅[y]es / ⛔️[n]o / 🅰[a]ll / 📝[i]nstruct? '
        answer  = chat.confirm?(prompt:)&.to_s
        resolve = 'You **MUST** ask the user for instructions on how to proceed!!!'
        case answer
        when ?a
          @deny_all = true
          confirmed = :denied
        when ?y
          confirmed = :explicit
        when ?n
          confirmed = :denied
        else
          confirmed = :denied
          instr     = chat.ask?(prompt: '📝 Instructions (C-c ⇨ cancel): ')
          instr.nil? and redo
          instr     = instr&.strip
          resolve   = instr.full? || resolve
        end
      else
        feedback(
          "Executing tool %s\n%s" % [ bold { name }, italic { function }, ]
        )
      end
    end

    [confirmed, resolve]
  end
end
