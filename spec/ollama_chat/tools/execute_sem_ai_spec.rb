describe OllamaChat::Tools::ExecuteSemAI do
  let :chat do
    OllamaChat::Chat.new(argv: chat_default_config)
  end

  connect_to_ollama_server

  it 'can have name' do
    expect(described_class.new(chat).name).to eq 'execute_sem_ai'
  end

  it 'can have tool' do
    expect(described_class.new(chat).tool).to be_a Ollama::Tool
  end

  it 'can be converted to hash' do
    expect(described_class.new(chat).to_hash).to be_a Hash
  end

  context 'when executed successfully' do
    let(:command) { 'status --project my-app --branch main' }

    before do
      expect(OC::OLLAMA::CHAT::TOOLS::SEMAPHORE).to receive(:SEM_AI?).and_return('true')
      system('true') # reset $? to exit 0
      expect(OllamaChat::Utils::Fetcher).to receive(:execute)
        .with(%w[true status --project my-app --branch main])
        .and_return('{ "state": "green" }')
    end

    it 'returns JSON containing cmd and result' do
      tool_call = double(
        'ToolCall',
        function: double(
          name: 'execute_sem_ai',
          arguments: double(command:)
        )
      )

      result = described_class.new(chat).execute(tool_call)

      expect(result).to be_a String
      json = json_object(result)
      expect(json.cmd).to include('true')
      expect(json.cmd).to include('my-app')
      expect(json.result).to eq '{ "state": "green" }'
      expect(json.message).to include('"state"')
    end
  end

  context 'when build_command constructs the argv' do
    let(:tool) { described_class.new(chat).expose }

    it 'prepends the sem-ai path to the split arguments' do
      expect(
        tool.build_command('/opt/sem-ai', 'project list')
      ).to eq %w[/opt/sem-ai project list]
    end

    it 'strips a leading bare sem-ai so the executable is not doubled' do
      expect(
        tool.build_command('/opt/sem-ai', 'sem-ai project list')
      ).to eq %w[/opt/sem-ai project list]
    end

    it 'strips a leading sem-ai given as a path' do
      expect(
        tool.build_command('/opt/sem-ai', './sem-ai project list')
      ).to eq %w[/opt/sem-ai project list]
    end
  end

  context 'when sem-ai returns pretty-printed JSON' do
    let(:command) { 'status --project my-app --branch main' }

    before do
      expect(OC::OLLAMA::CHAT::TOOLS::SEMAPHORE).to receive(:SEM_AI?).and_return('true')
      system('true') # reset $? to exit 0
      expect(OllamaChat::Utils::Fetcher).to receive(:execute)
        .with(%w[true status --project my-app --branch main])
        .and_return(<<~EOT)
          {
            "state": "green"
          }
        EOT
    end

    it 'reports (structured result) instead of a bare brace' do
      tool_call = double(
        'ToolCall',
        function: double(
          name: 'execute_sem_ai',
          arguments: double(command:)
        )
      )

      result = described_class.new(chat).execute(tool_call)

      json = json_object(result)
      expect(json.message).to eq '(structured result)'
    end
  end

  context 'when sem-ai returns a JSON array on its own first line' do
    let(:command) { 'project list' }

    before do
      expect(OC::OLLAMA::CHAT::TOOLS::SEMAPHORE).to receive(:SEM_AI?).and_return('true')
      system('true') # reset $? to exit 0
      expect(OllamaChat::Utils::Fetcher).to receive(:execute)
        .with(%w[true project list])
        .and_return(<<~EOT)
          [
            { "name": "my-app" }
          ]
        EOT
    end

    it 'reports (structured result) instead of a bare bracket' do
      tool_call = double(
        'ToolCall',
        function: double(
          name: 'execute_sem_ai',
          arguments: double(command:)
        )
      )

      result = described_class.new(chat).execute(tool_call)

      json = json_object(result)
      expect(json.message).to eq '(structured result)'
    end
  end

  context 'when sem-ai returns plain-text output' do
    let(:command) { 'version' }

    before do
      expect(OC::OLLAMA::CHAT::TOOLS::SEMAPHORE).to receive(:SEM_AI?).and_return('true')
      system('true') # reset $? to exit 0
      expect(OllamaChat::Utils::Fetcher).to receive(:execute)
        .with(%w[true version])
        .and_return("sem-ai 0.4.1\nbuild: abc123\n")
    end

    it 'uses the first line as the message' do
      tool_call = double(
        'ToolCall',
        function: double(
          name: 'execute_sem_ai',
          arguments: double(command:)
        )
      )

      result = described_class.new(chat).execute(tool_call)

      json = json_object(result)
      expect(json.message).to eq 'sem-ai 0.4.1'
    end
  end

  context 'when command contains quoted arguments' do
    let(:command) { 'workflow list --project my-app --branch "feature/main"' }

    before do
      expect(OC::OLLAMA::CHAT::TOOLS::SEMAPHORE).to receive(:SEM_AI?).and_return('true')
      system('true') # reset $? to exit 0
      expect(OllamaChat::Utils::Fetcher).to receive(:execute)
        .with(['true', 'workflow', 'list', '--project', 'my-app', '--branch', 'feature/main'])
        .and_return('{ "workflows": [] }')
    end

    it 'parses shell-quoted arguments correctly' do
      tool_call = double(
        'ToolCall',
        function: double(
          name: 'execute_sem_ai',
          arguments: double(command:)
        )
      )

      result = described_class.new(chat).execute(tool_call)

      json = json_object(result)
      expect(json.result).to eq '{ "workflows": [] }'
    end
  end

  context 'when command is missing or invalid' do
    it 'returns an error JSON due to ToolFunctionArgumentError' do
      tool_call = double(
        'ToolCall',
        function: double(
          name: 'execute_sem_ai',
          arguments: double(command: nil)
        )
      )

      result = described_class.new(chat).execute(tool_call)

      json = json_object(result)
      expect(json.error).to eq('OllamaChat::ToolFunctionArgumentError')
    end
  end

  context 'when fetcher raises an exception' do
    before do
      expect(OC::OLLAMA::CHAT::TOOLS::SEMAPHORE).to receive(:SEM_AI?).and_return('true')
      expect(OllamaChat::Utils::Fetcher).to receive(:execute)
        .and_raise('sem-ai: command not found')
    end

    it 'returns a JSON with the error class and message' do
      tool_call = double(
        'ToolCall',
        function: double(
          name: 'execute_sem_ai',
          arguments: double(command: 'project list')
        )
      )

      result = described_class.new(chat).execute(tool_call)

      json = json_object(result)
      expect(json.error).to eq('RuntimeError')
      expect(json.message).to include('sem-ai: command not found')
    end
  end

  context 'when sem-ai exits with non-zero status' do
    before do
      expect(OC::OLLAMA::CHAT::TOOLS::SEMAPHORE).to receive(:SEM_AI?).and_return('false')
    end

    it 'returns a JSON with ExecuteError' do
      tool_call = double(
        'ToolCall',
        function: double(
          name: 'execute_sem_ai',
          arguments: double(command: 'status --project my-app')
        )
      )

      result = described_class.new(chat).execute(tool_call)

      json = json_object(result)
      expect(json.error).to eq('OllamaChat::ExecuteError')
      expect(json.message).to include('exited with code 1')
    end
  end
end
