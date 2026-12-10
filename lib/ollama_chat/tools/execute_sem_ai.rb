# A tool for executing sem-ai CLI commands.
#
# This tool allows the chat client to run `sem-ai` subcommands against
# Semaphore CI/CD — workflows, pipelines, jobs, analytics, test
# intelligence, deploy targets, and compound diagnostics. It integrates
# with the Ollama tool calling system to provide CI/CD capabilities.
#
# The command string is parsed with Shellwords.shellsplit to safely
# handle quoted arguments (e.g. JQL, branch names) before execution.
class OllamaChat::Tools::ExecuteSemAI
  include OllamaChat::Tools::Concern

  # @return [String] the registered name for this tool
  def self.register_name = 'execute_sem_ai'

  # Returns the tool definition for use with the Ollama API.
  #
  # @return [OllamaChat::Tool] The tool definition
  def tool
    Tool.new(
      type: 'function',
      function: Tool::Function.new(
        name:,
        description: <<~EOT,
          sem-ai CLI executor – Runs a `sem-ai` subcommand against Semaphore
          CI/CD. Command families: `project`, `workflow` (list, show, run,
          rerun, stop), `pipeline` (show, list, stop, rebuild, promote,
          topology), `job` (list, show, log, stop), `analytics` (summary,
          duration, failures, queue, deploys, trend), `test` (summary,
          report, flaky), `deploy`, `secret`, `artifact`, and compound
          one-call diagnostics: `status`, `diagnose`, `health`,
          `critical-path`, `blast-radius`, `rerun-failed`. Output is JSON
          by default. Use `sem-ai discover` to list the full command tree
          and `--examples` on any command for syntax. Read-only commands
          are safe; mutations (run, rerun, stop, promote, create, delete)
          change CI/CD state.
        EOT
        parameters: Tool::Function::Parameters.new(
          type: 'object',
          properties: {
            command: Tool::Function::Parameters::Property.new(
              type: 'string',
              description: 'The sem-ai subcommand and arguments, ' \
                            'e.g. "status --project my-app --branch main" ' \
                            'or "diagnose --project my-app"'
            ),
          },
          required: %w[command]
        )
      )
    )
  end

  # Executes the sem-ai command with the provided arguments.
  #
  # @param tool_call [OllamaChat::Tool::Call] The tool call with arguments
  # @param opts [Hash] Additional options
  # @return [String] The execution result as JSON string
  def execute(tool_call, **opts)
    command = tool_call.function.arguments.command
    command.full? or raise OllamaChat::ToolFunctionArgumentError,
      'require a command for sem-ai'
    sem_ai_path = OC::OLLAMA::CHAT::TOOLS::SEMAPHORE::SEM_AI? or
      raise OllamaChat::ConfigMissingError,
        'Require env var %s configuration for sem-ai CLI' %
          OC::OLLAMA::CHAT::TOOLS::SEMAPHORE::SEM_AI!.env_var_name
    cmd    = build_command(sem_ai_path, command)
    result = OllamaChat::Utils::Fetcher.execute(cmd, &:read)
    if status = $?.exitstatus.nonzero?
      raise OllamaChat::ExecuteError,
        "sem-ai #{command} exited with code #{status}:\n#{result}"
    end
    chat.log(:info, 'sem-ai executed', data: { tool: name, command: })
    first   = result.lines.map(&:strip).reject(&:empty?).first
    first   = '(structured result)' if first =~ /^[\[{]$/
    message = Kramdown::ANSI::Width.truncate(first || '(empty)', percentage: 90)
    { cmd:, result:, message: }.to_json
  rescue => e
    chat.log(:error, e, data: { tool: name, command: })
    { error: e.class, message: e.message }.to_json
  end

  # Builds the executable command array by parsing +command+ with
  # `Shellwords.shellsplit` and dropping a leading `sem-ai` token — the
  # LLM sometimes copies the full executable invocation from the sem-ai
  # docs.
  #
  # @param sem_ai_path [String] resolved path to the sem-ai executable
  # @param command [String] raw command string from the tool call
  # @return [Array<String>] the full command array to pass to the fetcher
  def build_command(sem_ai_path, command)
    args = Shellwords.shellsplit(command)
    args.shift if args.first && File.basename(args.first) == 'sem-ai'
    [sem_ai_path] + args
  end

  self
end.register
