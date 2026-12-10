describe OllamaChat::Tools::ExecuteSentry do
  let :chat do
    OllamaChat::Chat.new(argv: chat_default_config)
  end

  connect_to_ollama_server

  it 'can have name' do
    expect(described_class.new(chat).name).to eq 'execute_sentry'
  end

  it 'can have tool' do
    expect(described_class.new(chat).tool).to be_a Ollama::Tool
  end

  it 'can be converted to hash' do
    expect(described_class.new(chat).to_hash).to be_a Hash
  end

  context 'when executed successfully' do
    let(:command) { 'issue list --json' }

    before do
      expect(OC::OLLAMA::CHAT::TOOLS::SENTRY).to receive(:COMMAND?).and_return('true')
      system('true') # reset $? to exit 0
      expect(OllamaChat::Utils::Fetcher).to receive(:execute)
        .with(%w[true issue list --json])
        .and_return('[{ "id": "MYAPP-WQ" }]')
    end

    it 'returns JSON containing cmd and result' do
      tool_call = double(
        'ToolCall',
        function: double(
          name: 'execute_sentry',
          arguments: double(command:)
        )
      )

      result = described_class.new(chat).execute(tool_call)

      expect(result).to be_a String
      json = json_object(result)
      expect(json.cmd).to include('true')
      expect(json.cmd).to include('issue')
      expect(json.result).to eq '[{ "id": "MYAPP-WQ" }]'
      expect(json.message).to include('"id"')
    end
  end

  context 'when build_command constructs the argv' do
    let(:tool) { described_class.new(chat).expose }

    it 'prepends the sentry path to the split arguments' do
      expect(
        tool.build_command('/opt/sentry', 'issue list')
      ).to eq %w[/opt/sentry issue list]
    end

    it 'strips a leading bare sentry so the executable is not doubled' do
      expect(
        tool.build_command('/opt/sentry', 'sentry issue list')
      ).to eq %w[/opt/sentry issue list]
    end

    it 'strips a leading sentry given as a path' do
      expect(
        tool.build_command('/opt/sentry', './sentry issue list')
      ).to eq %w[/opt/sentry issue list]
    end
  end

  context 'when sentry returns pretty-printed JSON' do
    let(:command) { 'org list --json' }

    before do
      expect(OC::OLLAMA::CHAT::TOOLS::SENTRY).to receive(:COMMAND?).and_return('true')
      system('true') # reset $? to exit 0
      expect(OllamaChat::Utils::Fetcher).to receive(:execute)
        .with(%w[true org list --json])
        .and_return(<<~EOT)
          [
            { "slug": "my-org" }
          ]
        EOT
    end

    it 'reports (structured result) instead of a bare bracket' do
      tool_call = double(
        'ToolCall',
        function: double(
          name: 'execute_sentry',
          arguments: double(command:)
        )
      )

      result = described_class.new(chat).execute(tool_call)

      json = json_object(result)
      expect(json.message).to eq '(structured result)'
    end
  end

  context 'when sentry returns a rich table by default' do
    let(:command) { 'issue list' }

    before do
      expect(OC::OLLAMA::CHAT::TOOLS::SENTRY).to receive(:COMMAND?).and_return('true')
      system('true') # reset $? to exit 0
      expect(OllamaChat::Utils::Fetcher).to receive(:execute)
        .with(%w[true issue list])
        .and_return(<<~EOT)
          Issues from 3 projects:

          ╭─────────┬──────────┬────────────╮
          │ LEVEL   │ SHORT ID │ TITLE      │
          ╰─────────┴──────────┴────────────╯
        EOT
    end

    it 'uses the first non-empty line as the message' do
      tool_call = double(
        'ToolCall',
        function: double(
          name: 'execute_sentry',
          arguments: double(command:)
        )
      )

      result = described_class.new(chat).execute(tool_call)

      json = json_object(result)
      expect(json.message).to eq 'Issues from 3 projects:'
    end
  end

  context 'when command contains quoted arguments' do
    let(:command) { 'issue list --query "my query"' }

    before do
      expect(OC::OLLAMA::CHAT::TOOLS::SENTRY).to receive(:COMMAND?).and_return('true')
      system('true') # reset $? to exit 0
      expect(OllamaChat::Utils::Fetcher).to receive(:execute)
        .with(['true', 'issue', 'list', '--query', 'my query'])
        .and_return('[{ "id": "MYAPP-WQ" }]')
    end

    it 'parses shell-quoted arguments correctly' do
      tool_call = double(
        'ToolCall',
        function: double(
          name: 'execute_sentry',
          arguments: double(command:)
        )
      )

      result = described_class.new(chat).execute(tool_call)

      json = json_object(result)
      expect(json.result).to eq '[{ "id": "MYAPP-WQ" }]'
    end
  end

  context 'when command is missing or invalid' do
    it 'returns an error JSON due to ToolFunctionArgumentError' do
      tool_call = double(
        'ToolCall',
        function: double(
          name: 'execute_sentry',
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
      expect(OC::OLLAMA::CHAT::TOOLS::SENTRY).to receive(:COMMAND?).and_return('true')
      expect(OllamaChat::Utils::Fetcher).to receive(:execute)
        .and_raise('sentry: command not found')
    end

    it 'returns a JSON with the error class and message' do
      tool_call = double(
        'ToolCall',
        function: double(
          name: 'execute_sentry',
          arguments: double(command: 'issue list')
        )
      )

      result = described_class.new(chat).execute(tool_call)

      json = json_object(result)
      expect(json.error).to eq('RuntimeError')
      expect(json.message).to include('sentry: command not found')
    end
  end

  context 'when sentry exits with non-zero status' do
    before do
      expect(OC::OLLAMA::CHAT::TOOLS::SENTRY).to receive(:COMMAND?).and_return('false')
    end

    it 'returns a JSON with ExecuteError' do
      tool_call = double(
        'ToolCall',
        function: double(
          name: 'execute_sentry',
          arguments: double(command: 'issue list')
        )
      )

      result = described_class.new(chat).execute(tool_call)

      json = json_object(result)
      expect(json.error).to eq('OllamaChat::ExecuteError')
      expect(json.message).to include('exited with code 1')
    end
  end
end
