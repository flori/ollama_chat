describe OllamaChat::ToolCallProcessor do
  let :chat do
    OllamaChat::Chat.new(argv: chat_default_config).expose
  end

  let :processor do
    chat.tool_call_processor
  end

  connect_to_ollama_server

  describe '#results' do
    it 'returns an empty hash initially' do
      expect(processor.results).to eq({})
    end
  end

  describe '#drain' do
    it 'yields tool results to the provided block and then clears them' do
      processor.instance_variable_set(:@results, {
        'read_file' => ['Content of file A', 'Content of file B']
      })

      processed = []
      processor.drain do |index, tool, content|
        processed << { idx: index, t: tool, c: content }
      end

      expect(processed).to eq([
        { idx: 0, t: 'read_file', c: 'Content of file A' },
        { idx: 1, t: 'read_file', c: 'Content of file B' }
      ])
      expect(processor.results).to be_empty
    end

    it 'returns false if there are no results to process' do
      processor.instance_variable_set(:@results, {})
      expect(processor.drain { }).to be false
    end
  end

  describe '#clear!' do
    it 'empties the results hash' do
      processor.instance_variable_set(:@results, {
        'read_file' => ['some content']
      })
      processor.clear!
      expect(processor.results).to be_empty
    end
  end

  describe '#handle' do
    let :tool_call do
      double('tool_call', function: double('function', name: 'roll_dice'))
    end

    let :message do
      double('message', ask_and_send: true, tool_calls: [tool_call])
    end

    let :response do
      double('response', message:)
    end

    context 'when tools support is disabled' do
      before do
        allow(chat.tools_support).to receive(:off?).and_return(true)
      end

      it 'returns a tools_disabled result per tool call without executing' do
        processor.handle(response)
        data = JSON.parse(processor.results['roll_dice'].first)
        expect(data['error']).to eq('tools_disabled')
        expect(data['message']).to include('/tools on')
      end
    end

    context 'when tools require confirmation' do
      let :tool_call_a do
        double('tool_call', function: double('function', name: 'tool_a'))
      end
      let :tool_call_b do
        double('tool_call', function: double('function', name: 'tool_b'))
      end
      let :tool_call_c do
        double('tool_call', function: double('function', name: 'tool_c'))
      end
      let :message do
        double('message',
               ask_and_send: true,
               tool_calls: [tool_call_a, tool_call_b, tool_call_c])
      end
      let :response do
        double('response', message:)
      end

      before do
        allow(processor.chat.tools_support).to receive(:off?).and_return(false)
        allow(processor.chat).to receive(:tool_configured?).and_return(true)
        allow(processor.chat).to receive(:tool_registered?).and_return(true)
        allow(processor.chat).to receive(:tool_enabled?).and_return(true)
        tf = double('tool_function',
                    require_confirmation?:    true,
                    result_display_timeout?: nil)
        allow(processor.chat).to receive(:tool_function).and_return(tf)
      end

      it 'denies all remaining tool calls when a is pressed' do
        allow(processor.chat).to receive(:confirm?).and_return('a', nil)
        processor.handle(response)

        %w[tool_a tool_b tool_c].each do |name|
          expect(processor.results[name].size).to eq(1)
          data = JSON.parse(processor.results[name].first)
          expect(data['message']).to eq('User denied confirmation!')
        end
        # First denial is a plain deny, subsequent ones carry the
        # deny-all resolve message
        first = JSON.parse(processor.results['tool_a'].first)
        second = JSON.parse(processor.results['tool_b'].first)
        expect(first['resolve']).to include('ask the user for instructions')
        expect(second['resolve']).to include('denied all remaining')
      end

      it 'executes confirmed call then denies rest on a' do
        allow(processor.chat).to receive(:confirm?).and_return('y', 'a', nil, nil)
        tool = double('tool')
        allow(OllamaChat::Tools).to receive(:registered_tool)
          .with('tool_a', chat: processor.chat).and_return(tool)
        allow(tool).to receive(:execute).and_return('{"success":true}')

        processor.handle(response)

        expect(processor.results['tool_a'].size).to eq(1)
        expect(processor.results['tool_b'].size).to eq(1)
        expect(processor.results['tool_c'].size).to eq(1)
        # tool_a was executed, tool_b and tool_c were denied
        data_b = JSON.parse(processor.results['tool_b'].first)
        expect(data_b['message']).to eq('User denied confirmation!')
        data_c = JSON.parse(processor.results['tool_c'].first)
        expect(data_c['resolve']).to include('denied all remaining')
      end

      it 'shows [a]ll in the confirmation prompt' do
        prompt_seen = nil
        allow(processor.chat).to receive(:confirm?) do |**kwargs|
          prompt_seen ||= kwargs[:prompt]
          'a'
        end
        processor.handle(response)
        expect(prompt_seen).to include('[a]ll')
      end

      it 'resets deny_all state between turns' do
        allow(processor.chat).to receive(:confirm?).and_return('a', nil)
        processor.handle(response)
        expect(processor.instance_variable_get(:@deny_all)).to be true

        # Second turn: a single confirmed call proves the flag was
        # reset (a stale deny-all would have auto-denied it instead)
        single_call = double('tool_call',
                             function: double('function', name: 'tool_a'))
        single_msg  = double('message',
                             ask_and_send: true, tool_calls: [single_call])
        single_resp = double('response', message: single_msg)
        allow(processor.chat).to receive(:confirm?).and_return('y')
        tool = double('tool')
        allow(OllamaChat::Tools).to receive(:registered_tool)
          .with('tool_a', chat: processor.chat).and_return(tool)
        allow(tool).to receive(:execute).and_return('{"success":true}')
        processor.handle(single_resp)
      end
    end
  end
end
