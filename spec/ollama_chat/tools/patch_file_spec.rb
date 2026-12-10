describe OllamaChat::Tools::PatchFile do
  let(:chat) do
    OllamaChat::Chat.new(argv: chat_default_config)
  end

  connect_to_ollama_server

  let :tool do
    described_class.new(chat).expose
  end

  let :test_file do
    asset_tmp_path('tmp/patch_test.txt').to_s
  end

  it 'can have name' do
    expect(tool.name).to eq 'patch_file'
  end

  it 'can have tool' do
    expect(tool.tool).to be_a Ollama::Tool
  end

  it 'can be converted to hash' do
    expect(tool.to_hash).to be_a Hash
  end

  describe 'coordinate-based patching logic' do
    before do
      File.write(test_file, <<~EOT)
        class User
          def name
            "Florian"
          end

          def age
            30
          end
        end
      EOT
    end

    after do
      File.delete(test_file) if File.exist?(test_file)
    end

    it 'replaces a single line correctly' do
      edits = [{ start_line: 3, end_line: 3, text: '"Miyu"' }]
      result = tool.apply_edits(File.read(test_file), edits)
      expect(result).to include('"Miyu"')
      expect(result).not_to include('"Florian"')
    end

    it 'applies when boundary hashes match' do
      edits = [{ start_line: 3, end_line: 3, start_hash: '0488', text: '"Miyu"' }]
      result = tool.apply_edits(File.read(test_file), edits)
      expect(result).to include('"Miyu"')
    end

    it 'defaults end_line to start_line for implicit single-line replacements' do
      edits = [{ start_line: 3, text: '"Surgical Miyu"' }]
      result = tool.apply_edits(File.read(test_file), edits)
      expect(result).to include('"Surgical Miyu"')
      expect(result).not_to include('"Florian"')
    end

    it 'replaces a multi-line block using heredocs' do
      new_block = <<~EOT
        def name
          "Surgical Miyu"
          puts "Precision active!"
        end
      EOT
      # Replace lines 2-4 (the name method)
      edits = [{ start_line: 2, end_line: 4, text: new_block.chomp }]
      result = tool.apply_edits(File.read(test_file), edits)
      expect(result).to include('puts "Precision active!"')
    end

    it 'applies multiple edits in reverse order without shifting' do
      edits = [
        { start_line: 2, end_line: 4, text: 'def name; "Top"; end' },
        { start_line: 6, end_line: 8, text: 'def age; 28; end' }
      ]
      result = tool.apply_edits(File.read(test_file), edits)
      expect(result).to include('"Top"')
      expect(result).to include('28')
    end

    it 'raises error on overlapping ranges' do
      edits = [
        { start_line: 2, end_line: 4, text: 'A' },
        { start_line: 3, end_line: 5, text: 'B' }
      ]
      expect { tool.apply_edits(File.read(test_file), edits) }.to\
        raise_error(OllamaChat::ToolFunctionArgumentError, /Overlapping/)
    end

    it 'raises error on out-of-bounds ranges' do
      edits = [{ start_line: 100, end_line: 101, text: 'Void' }]
      expect { tool.apply_edits(File.read(test_file), edits) }.to\
        raise_error(OllamaChat::ToolFunctionArgumentError, /Invalid range/)
    end

    it 'raises error when an edit is missing start_line' do
      edits = [
        { start_line: 2, end_line: 4, text: 'Valid' },
        { text: 'Missing start line' }
      ]
      expect { tool.apply_edits(File.read(test_file), edits) }.to\
        raise_error(OllamaChat::ToolFunctionArgumentError, /Edit #2 is missing a start_line/)
    end

    it 'raises error when the text key is omitted' do
      edits = [
        { start_line: 6, end_line: 8 },
      ]
      expect { tool.apply_edits(File.read(test_file), edits) }.to\
        raise_error(OllamaChat::ToolFunctionArgumentError, /missing the text key/)
    end

    it 'deletes a range when text is explicitly nil' do
      edits = [
        { start_line: 6, end_line: 8, text: nil },
      ]
      result = tool.apply_edits(File.read(test_file), edits)
      expect(result).not_to include('def age')
      expect(result).not_to include('30')
    end

    it 'raises error when patching line 1 of an empty file' do
      edits = [{ start_line: 1, end_line: 1, text: 'Initial content' }]
      expect { tool.apply_edits('', edits) }.to\
        raise_error(OllamaChat::ToolFunctionArgumentError, /out of range/)
    end
  end

  it 'can be executed successfully with valid edits' do
    const_conf_as('OC::DIFF_TOOL' => Pathname.new(`which true`.chomp))
    File.write(test_file, "Line 1\nLine 2\n")
    edits = [{ start_line: 2, end_line: 2, start_hash: '3e11', text: 'Modified Line 2' }]
    args_double = double('Arguments', path: test_file, edits:)
    tool_call = double('ToolCall', function: double(name: 'patch_file', arguments: args_double))

    tmp_double = double('Tempfile', write: true, flush: true, path: '/tmp/test_patch')
    expect(chat).to receive(:edit_text_block).with(/Modified Line 2/, any_args).and_yield(tmp_double)
    expect(tool).to receive(:system).and_return(true)
    expect(tool).to receive(:digest).and_return 'old', 'new'

    result = tool.execute(tool_call)
    expect(json_object(result).success).to eq true
    expect(described_class.summary_template(result:))\
      .to match(/Successfully applied patch to/)
  ensure
    File.delete(test_file) if File.exist?(test_file)
  end

  it 'can handle execution errors gracefully when edits are missing' do
    args_double = double('Arguments', path: test_file, edits: nil)
    tool_call = double('ToolCall', function: double(name: 'patch_file', arguments: args_double))

    result = tool.execute(tool_call)
    expect(json_object(result).error).to eq 'OllamaChat::ToolFunctionArgumentError'
    expect(described_class.summary_template(result:))\
      .to match(/Failed to apply patch to file/)
  end

  it 'can handle execution errors gracefully when path is not expected' do
    args_double = double('Arguments', path: '/etc/passwd', edits: [])
    tool_call = double('ToolCall', function: double(name: 'patch_file', arguments: args_double))

    result = tool.execute(tool_call)
    expect(json_object(result).error).to eq 'OllamaChat::InvalidPathError'
  end

  it 'raises error when edits is not an array' do
    args_double = double('Arguments', path: test_file, edits: { invalid: 'hash' })
    tool_call = double('ToolCall', function: double(name: 'patch_file', arguments: args_double))

    result = tool.execute(tool_call)
    expect(json_object(result).error).to eq 'OllamaChat::ToolFunctionArgumentError'
  end

  it 'raises error when path is missing' do
    args_double = double('Arguments', path: '', edits: [])
    tool_call = double('ToolCall', function: double(name: 'patch_file', arguments: args_double))

    result = tool.execute(tool_call)
    expect(json_object(result).error).to eq 'OllamaChat::ToolFunctionArgumentError'
  end

  it 'raises error when an edit is missing start_hash' do
    args_double = double('Arguments', path: test_file, edits: [{ start_line: 2, text: 'X' }])
    tool_call = double('ToolCall', function: double(name: 'patch_file', arguments: args_double))

    result = tool.execute(tool_call)
    json = json_object(result)
    expect(json.error).to eq 'OllamaChat::ToolFunctionArgumentError'
    expect(json.message).to include('start_hash')
  end

  it 'raises error when a boundary hash mismatches' do
    File.write(test_file, "Line 1\nLine 2\n")
    edits = [{ start_line: 2, end_line: 2, start_hash: 'deadbeef', text: 'X' }]
    args_double = double('Arguments', path: test_file, edits:)
    tool_call = double('ToolCall', function: double(name: 'patch_file', arguments: args_double))

    result = tool.execute(tool_call)
    json = json_object(result)
    expect(json.error).to eq 'OllamaChat::ToolFunctionArgumentError'
    expect(json.message).to include('Hash mismatch')
  ensure
    File.delete(test_file) if File.exist?(test_file)
  end

  describe 'syntax check integration' do
    let :test_rb_file do
      asset_tmp_path('tmp/patch_syntax.rb').to_s
    end

    after do
      File.delete(test_rb_file) if File.exist?(test_rb_file)
    end

    it 'includes syntax_check fail on broken .rb patch' do
      const_conf_as('OC::DIFF_TOOL' => Pathname.new(`which true`.chomp))
      File.write(test_rb_file, "def foo\n  42\nend\n")
      edits = [{ start_line: 2, end_line: 2, start_hash: 'e65d', text: 'end' }]
      args_double = double('Arguments', path: test_rb_file, edits:)
      tool_call = double('ToolCall', function: double(name: 'patch_file', arguments: args_double))

      tmp_double = double('Tempfile', write: true, flush: true, path: '/tmp/test_patch')
      expect(chat).to receive(:edit_text_block).and_yield(tmp_double)
      expect(tool).to receive(:system).and_return(true)
      expect(tool).to receive(:digest).and_return 'old', 'new'

      checker = double('checker', cmd: ['ruby', '-wc'])
      expect(chat).to receive(:syntax_checker_for).twice
        .and_return(checker)
      expect(chat).to receive(:run_syntax_check).with(checker, any_args).twice
        .and_return(
          { status: 'pass', output: '' },
          { status: 'fail',
            output: "test.rb:2: syntax error" }
        )

      result = tool.execute(tool_call)
      json = json_object(result)
      expect(json.message).to include('❌ Syntax error detected')
      expect(json.syntax_check[:status]).to eq 'fail'
    end

    it 'omits syntax_check when no checker matches' do
      const_conf_as('OC::DIFF_TOOL' => Pathname.new(`which true`.chomp))
      File.write(test_file, "Line 1\nLine 2\n")
      edits = [{ start_line: 2, end_line: 2, start_hash: '3e11', text: 'Modified' }]
      args_double = double('Arguments', path: test_file, edits:)
      tool_call = double('ToolCall', function: double(name: 'patch_file', arguments: args_double))

      tmp_double = double('Tempfile', write: true, flush: true, path: '/tmp/test_patch')
      expect(chat).to receive(:edit_text_block).and_yield(tmp_double)
      expect(tool).to receive(:system).and_return(true)
      expect(tool).to receive(:digest).and_return 'old', 'new'
      expect(chat).to receive(:syntax_checker_for).twice
        .and_return(nil)

      result = tool.execute(tool_call)
      json = json_object(result)
      expect(json.syntax_check).to be_nil
    end

    it 'rejects patch on pre-flight failure when no key is pressed' do
      File.write(test_rb_file, "def foo\n  42\nend\n")
      edits = [{ start_line: 2, end_line: 2, start_hash: 'e65d', text: 'end' }]
      args_double = double('Arguments', path: test_rb_file, edits:)
      tool_call = double('ToolCall', function: double(name: 'patch_file', arguments: args_double))

      checker = double('checker', cmd: ['ruby', '-wc'])
      expect(chat).to receive(:syntax_checker_for).and_return(checker)
      expect(chat).to receive(:run_syntax_check).with(checker, any_args)
        .and_return({ status: 'fail',
                      output: "test.rb:2: syntax error" })
      expect(chat).to receive(:confirm?).and_return(nil)
      expect(chat).not_to receive(:edit_text_block)

      result = tool.execute(tool_call)
      json = json_object(result)
      expect(json.error).to eq 'OllamaChat::ToolFunctionArgumentError'
      expect(json.message).to include('Pre-flight syntax check failed')
    ensure
      File.delete(test_rb_file) if File.exist?(test_rb_file)
    end

    it 'proceeds to diff when p is pressed on pre-flight failure' do
      const_conf_as('OC::DIFF_TOOL' => Pathname.new(`which true`.chomp))
      File.write(test_rb_file, "def foo\n  42\nend\n")
      edits = [{ start_line: 2, end_line: 2, start_hash: 'e65d', text: 'end' }]
      args_double = double('Arguments', path: test_rb_file, edits:)
      tool_call = double('ToolCall', function: double(name: 'patch_file', arguments: args_double))

      tmp_double = double('Tempfile', write: true, flush: true, path: '/tmp/test_patch')
      expect(chat).to receive(:edit_text_block).and_yield(tmp_double)
      expect(tool).to receive(:system).and_return(true)
      expect(tool).to receive(:digest).and_return 'old', 'new'

      checker = double('checker', cmd: ['ruby', '-wc'])
      expect(chat).to receive(:syntax_checker_for).twice.and_return(checker)
      expect(chat).to receive(:run_syntax_check).with(checker, any_args).twice
        .and_return(
          { status: 'fail', output: "test.rb:2: syntax error" },
          { status: 'pass', output: '' }
        )
      expect(chat).to receive(:confirm?).and_return('p')

      result = tool.execute(tool_call)
      json = json_object(result)
      expect(json.success).to eq true
    ensure
      File.delete(test_rb_file) if File.exist?(test_rb_file)
    end
  end
end
