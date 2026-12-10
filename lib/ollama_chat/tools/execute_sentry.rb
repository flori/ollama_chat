# A tool for executing sentry CLI commands.
#
# This tool allows the chat client to run `sentry` subcommands against
# Sentry — issues, organizations, projects, and Seer AI root-cause
# analysis. It integrates with the Ollama tool calling system to provide
# error-tracking and observability capabilities.
#
# The command string is parsed with Shellwords.shellsplit to safely
# handle quoted arguments (e.g. slugs, search terms) before execution.
# Output is a rich table by default; append `--json` to any command for
# structured, parseable output.
class OllamaChat::Tools::ExecuteSentry
  include OllamaChat::Tools::Concern

  # @return [String] the registered name for this tool
  def self.register_name = 'execute_sentry'

  # Returns the tool definition for use with the Ollama API.
  #
  # @return [OllamaChat::Tool] The tool definition
  def tool
    Tool.new(
      type: 'function',
      function: Tool::Function.new(
        name:,
        description: <<~EOT,
          sentry CLI executor – Runs a `sentry` subcommand against Sentry.
          Command families: `issue` (list, explain, plan, open), `org`
          (list), `project`, and `auth`. `issue explain <id>` and
          `issue plan` run Seer AI root-cause analysis and produce a fix
          plan. The CLI auto-detects the project from `.env`; no config
          file or flags are required. Output is a rich table by default —
          append `--json` to any command for structured, parseable JSON.
          Most commands are read-only.
        EOT
        parameters: Tool::Function::Parameters.new(
          type: 'object',
          properties: {
            command: Tool::Function::Parameters::Property.new(
              type: 'string',
              description: 'The sentry subcommand and arguments, ' \
                            'e.g. "issue list --json" ' \
                            'or "issue explain f-79"'
            ),
          },
          required: %w[command]
        )
      )
    )
  end

  # Executes the sentry command with the provided arguments.
  #
  # @param tool_call [OllamaChat::Tool::Call] The tool call with arguments
  # @param opts [Hash] Additional options
  # @return [String] The execution result as JSON string
  def execute(tool_call, **opts)
    command = tool_call.function.arguments.command
    command.full? or raise OllamaChat::ToolFunctionArgumentError,
      'require a command for sentry'
    sentry_path = OC::OLLAMA::CHAT::TOOLS::SENTRY::COMMAND? or
      raise OllamaChat::ConfigMissingError,
        'Require env var %s configuration for sentry binary' %
          OC::OLLAMA::CHAT::TOOLS::SENTRY::COMMAND!.env_var_name
    cmd    = build_command(sentry_path, command)
    result = OllamaChat::Utils::Fetcher.execute(cmd, &:read)
    if status = $?.exitstatus.nonzero?
      raise OllamaChat::ExecuteError,
        "sentry #{command} exited with code #{status}:\n#{result}"
    end
    chat.log(:info, 'sentry executed', data: { tool: name, command: })
    first   = result.lines.map(&:strip).reject(&:empty?).first
    first   = '(structured result)' if first =~ /^[\[{]$/
    message = Kramdown::ANSI::Width.truncate(first || '(empty)', percentage: 90)
    { cmd:, result:, message: }.to_json
  rescue => e
    chat.log(:error, e, data: { tool: name, command: })
    { error: e.class, message: e.message }.to_json
  end

  # Builds the executable command array by parsing +command+ with
  # `Shellwords.shellsplit` and dropping a leading `sentry` token — the
  # LLM sometimes copies the full executable invocation from the sentry
  # docs.
  #
  # @param sentry_path [String] resolved path to the sentry executable
  # @param command [String] raw command string from the tool call
  # @return [Array<String>] the full command array to pass to the fetcher
  def build_command(sentry_path, command)
    args = Shellwords.shellsplit(command)
    args.shift if args.first && File.basename(args.first) == 'sentry'
    [sentry_path] + args
  end

  self
end.register
