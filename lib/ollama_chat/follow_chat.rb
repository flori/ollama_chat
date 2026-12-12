# A class that handles chat responses and manages the flow of conversation
# between the user and Ollama models.
#
# This class is responsible for processing Ollama API responses, updating
# message history, displaying formatted output to the terminal, and managing
# voice synthesis for spoken responses. It acts as a handler for streaming
# responses and ensures proper formatting and display of both regular content
# and thinking annotations.
class OllamaChat::FollowChat
  include Ollama
  include Ollama::Handlers::Concern
  include Term::ANSIColor
  include OllamaChat::MessageFormat
  include OllamaChat::Utils::ValueFormatter
  include OllamaChat::Feedback

  # Tee output to an internal buffer while writing to a wrapped
  # `STDOUT`-like IO. Used during streaming to accumulate the final
  # rendered frame so it can be flushed to the main screen after the
  # alternate screen buffer is exited.
  #
  # Only the most recent frame is retained: `print` clears the buffer
  # when it receives an `erase_display` escape, matching the full-redraw
  # strategy of `display_formatted_terminal_output`.
  #
  # @example
  #   buf = BufferIO.new(STDOUT)
  #   buf.print(buf.erase_display, 'hello')
  #   buf.string # => "hello"
  class BufferIO < StringIO
    # Creates a new BufferIO wrapping the given output.
    #
    # @param output [IO] the output stream to tee every print to
    def initialize(output)
      super('')
      output.sync     = true
      @wrapped_output = output
    end

    # @!attribute [r] wrapped_output
    #   @return [IO] the wrapped output stream
    attr_reader :wrapped_output

    # Writes to both the internal buffer and the wrapped output.
    # Clears the buffer when an `erase_display` escape is encountered.
    #
    # @param args [Array<String>] strings to print
    # @return [nil]
    def print(*args)
      args.each do |a|
        if a == erase_display
          string.clear
        end
        super(a)
      end
      @wrapped_output.print(*args)
      nil
    end

    private

    # Returns the ANSI escape sequence that clears the entire screen,
    # used as the buffer-clearing trigger in `#print`.
    #
    # @return [String] the `\e[2J` escape sequence
    def erase_display
      @erase_display ||+ Term::ANSIColor.erase_in_display(nil)
    end
  end

  # Initializes a new instance of OllamaChat::FollowChat.
  #
  # @param chat [OllamaChat::Chat] The chat object, which represents the
  #   conversation context.
  # @param messages [#to_a] A collection of message objects, representing the
  #   conversation history.
  # @param group_uuid [String, nil] The group UUID for the conversation.
  # @param voice [String, nil] (optional) The voice to speak with.
  # @param output [IO] (optional) The output stream where terminal output
  #   should be printed. Defaults to STDOUT.
  #
  # @return [OllamaChat::FollowChat] A new instance of OllamaChat::FollowChat.
  def initialize(chat:, messages:, group_uuid: nil, voice: nil, output: STDOUT)
    output = BufferIO.new(output)
    super(output:)
    @chat       = chat
    @messages   = messages
    @group_uuid = group_uuid
    @sender     = nil
    @say        = if voice && @chat.voice_handler.respond_to?(:new)
                    @chat.voice_handler.new(chat:, voice:)
                  else
                    NOP
                  end
  end

  # Returns the chat object representing the conversation context.
  #
  # @return [OllamaChat::Chat] The chat object.
  attr_reader :chat

  # Returns the conversation history (an array of message objects).
  #
  # @return [OllamaChat::MessageList<OllamaChat::Message>] The array of messages in
  #   the conversation.
  attr_reader :messages

  # Invokes the chat flow based on the provided Ollama server response.
  #
  # The response is expected to be a parsed JSON object containing information
  # about the user input and the assistant's response.
  #
  # If the response indicates an assistant message, this method:
  #   1. Ensures that an assistant response exists in the message history (if
  #      not already present).
  #   2. Updates the last message with the new content and thinking (if
  #      applicable).
  #   3. Displays the formatted terminal output for the user.
  #   4. Outputs the voice response (if configured).
  #
  # Regardless of whether an assistant message is present, this method also
  # outputs evaluation statistics (if applicable).
  #
  # @param [Ollama::Response] response The parsed JSON response from the Ollama
  #   server.
  #
  # @return [OllamaChat::FollowChat] The current instance for method chaining.
  def call(response)
    debug_output(response)

    if response&.message&.role == 'assistant'
      ensure_assistant_response_exists
      update_last_message(response)
      if chat.stream.on?
        unless @alternate_screen
          @alternate_screen = true
          output.wrapped_output.print enter_alternate_screen
        end
        display_formatted_terminal_output(height: Tins::Terminal.lines - 1)
      else
        if display_output
          display_formatted_terminal_output
        end
      end
      @say.call(response)
    end

    output_eval_stats(response)

    chat.tool_call_processor.handle(response)

    self
  end

  # Exits the alternate screen buffer and flushes the accumulated
  # rendered frame to the main screen. The frame is written to the
  # wrapped output (i.e. scrollback) after the alt-screen escape is
  # emitted, so the final assistant response persists in the terminal
  # history after the alt screen is dismissed.
  #
  # Safe to call unconditionally; a no-op when streaming is off or
  # the alt screen was never activated.
  #
  # @return [FollowChat] self, for chaining
  def finish
    if @alternate_screen
      @alternate_screen = false
      output.wrapped_output.print exit_alternate_screen
      output.wrapped_output.print output.string
    end
    self
  end

  private

  # The truncate_for_terminal method processes text to fit within a specified
  # number of lines.
  #
  # This method takes a text string and trims it to ensure it doesn't exceed
  # the maximum number of lines allowed for terminal display. If the text
  # exceeds the limit, only
  # the last N lines are retained where N equals the maximum lines parameter.
  #
  # @param text [ String ] the text content to be processed
  # @param max_lines [ Integer ] the maximum number of lines allowed (defaults to terminal lines)
  #
  # @return [ String ] the text truncated to fit within the specified line limit
  def truncate_for_terminal(text, max_lines: Tins::Terminal.lines)
    max_lines = max_lines.clamp(1..)
    lines = text.lines
    return text if lines.size <= max_lines
    lines[-max_lines..-1].join('')
  end

  # The ensure_assistant_response_exists method ensures that the last message
  # in the conversation is from the assistant role.
  #
  # If the last message is not from an assistant, it adds a new assistant
  # message with empty content and optionally includes thinking content if the
  # chat's think mode is enabled. It also updates the sender display variable to
  # reflect the assistant's message type and styling.
  def ensure_assistant_response_exists
    if @messages&.last&.role != 'assistant'
      message = Message.new(
        role:        'assistant',
        sender_name: chat.assistant,
        content:     '',
        thinking:    ('' if chat.think?),
        group_uuid:  @group_uuid
      )
      @messages << message
      @sender = display_sender(message)
    end
  end

  # The update_last_message method appends the content of a response to the
  # last message in the conversation. It also appends thinking content to the
  # last message if thinking is enabled and thinking content is present.
  #
  # @param response [ Object ] the response object containing message content
  #   and thinking
  def update_last_message(response)
    @messages.last.content << response.message&.content
    if chat.think? and response_thinking = response.message&.thinking.full?
      @messages.last.thinking << response_thinking
    end
  end

  # The prepare_last_message method processes and formats content and thinking
  # annotations for display.
  #
  # This method prepares the final content and thinking text by applying
  # appropriate formatting based on the chat's markdown and think loud
  # settings. It handles parsing of content through Kramdown::ANSI when
  # markdown is enabled, and applies annotation
  # formatting to both content and thinking text according to the chat's
  # configuration.
  #
  # @return [Array<String, String>] an array containing the processed content
  #   and thinking text
  # @return [Array<String, nil>] an array containing the processed content and
  #   nil if thinking is disabled
  def prepare_last_message
    content, thinking = @messages.last.content, @messages.last.thinking
    if chat.markdown.on?
      content = talk_annotate { chat.kramdown_ansi_parse(content) }
      if chat.think?
        thinking = think_annotate { chat.kramdown_ansi_parse(thinking) }
      end
    else
      content = talk_annotate { content }
      chat.think? and thinking = think_annotate { thinking }
    end
    return content&.chomp, thinking&.chomp
  end

  # The last_message_with_user method constructs a formatted string by
  # combining user information, newline characters, thinking annotations, and
  # content for display in the terminal output.
  #
  # @param height [Integer] the maximum number of lines to truncate the output
  #   to. Defaults to 0 (no truncation).
  #
  # @return [String] the formatted message string containing the user
  #   identifier, newline character, thinking annotation (if present), and
  #   content formatted for terminal display
  def last_message_with_user(height: 0)
    content, thinking = prepare_last_message
    content ||= ''
    result = if thinking.present?
               [ @sender + ":\n", thinking, ?\n, content ]
             else
               [ @sender + ":\n", content ]
             end * ''
    if height > 0
      result = truncate_for_terminal(result, max_lines: height)
    end
    result
  end

  # The display_formatted_terminal_output method formats and outputs the
  # terminal content by processing the last message's content and thinking,
  # then prints it to the output. It handles markdown parsing and annotation
  # based on chat settings, and ensures proper formatting with clear screen and
  # move home commands. The method takes into account whether markdown and
  # thinking modes are enabled to determine how to process and display the
  # content.
  #
  # @param height [Integer] the maximum number of lines to truncate the output
  #   to. Defaults to 0 (no truncation).
  def display_formatted_terminal_output(height: 0)
    output.print(
      move_home, erase_in_display(nil),
      last_message_with_user(height:)
    )
  end

  # The display_output method shows the last message in the conversation.
  #
  # This method delegates to the messages object's show_last method, which
  # displays the most recent non-user message in the conversation history.
  # It is typically used to provide message to the user about the last
  # response from the assistant.
  # @return [ nil, String ] the pager command or nil if no paging was
  #   performed.
  def display_output
    @messages.use_pager do |output|
      if chat.markdown.on?
        display_formatted_terminal_output(output)
      else
        output.print(last_message_with_user)
      end
    end
  end

  # Extracts performance statistics from an Ollama response and formats them
  # into a hash of human-readable strings and metrics.
  #
  # @param response [Object] the response object containing evaluation metrics
  # @return [Hash] a hash of formatted statistics including durations, counts, and rates
  def stats_hash(response)
    eval_duration        = response.eval_duration.to_f / 1e9
    prompt_eval_duration = response.prompt_eval_duration.to_f / 1e9
    {
      eval_duration:        Tins::Duration.new(eval_duration).to_human(style: :abbrev),
      eval_count:           response.eval_count.to_i,
      eval_rate:            "%.2f t/s" % (response.eval_count.to_i / eval_duration),
      prompt_eval_duration: Tins::Duration.new(prompt_eval_duration).to_human(style: :abbrev),
      prompt_eval_count:    response.prompt_eval_count.to_i,
      prompt_eval_rate:     "%.2f t/s" % (response.prompt_eval_count.to_i / prompt_eval_duration),
      total_duration:       Tins::Duration.new(response.total_duration / 1e9).to_human(style: :abbrev),
      load_duration:        Tins::Duration.new(response.load_duration / 1e9).to_human(style: :abbrev),
    }
  end

  # The eval_stats method processes a statistics hash and formats it into a
  # colored, readable string output.
  #
  # @param stats [Hash] the statistics hash containing evaluation metrics
  #
  # @return [String] a formatted string with statistical information about
  #   the evaluation process including durations, counts, and rates, styled
  #   with colors and formatting
  def eval_stats(stats)
    stats_text = stats.
      deep_transform(value: -> idx, v { idx =~ /_rate\z/ ? bold(v) + color(111) : v }).
      map { _1 * ?= } * ' '
    '📊 ' + color(111) {
      Kramdown::ANSI::Width.wrap(stats_text, percentage: 90).gsub(/(?<!\A)^/, '   ')
    }
  end

  # The output_eval_stats method extracts performance statistics from the response,
  # logs them to the chat history, and prints a formatted summary to the terminal.
  #
  # @param response [Object] the response object containing evaluation data
  def output_eval_stats(response)
    response.done or return
    stats = stats_hash(response)
    chat.log(:info, 'Ollama chat response received', data: { stats: })
    feedback(<<~EOT)

      \u{1F9E0} #{bold { 'Context Usage' }}: #{chat.context_usage_colored}
      #{eval_stats(stats)}
    EOT
  end

  # The debug_output method conditionally outputs the response object using jj
  # when debugging is enabled.
  #
  # @param response [ Object ] the response object to be outputted
  def debug_output(response)
    chat.debug and chat.log(:debug, response.to_json)
  end
end
