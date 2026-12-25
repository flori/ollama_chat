describe OllamaChat::Information do
  let :chat do
    OllamaChat::Chat.new(argv: chat_default_config).expose
  end

  connect_to_ollama_server

  before do
    const_conf_as(
      'OC::PAGER' => nil
    )
  end

  describe ::OllamaChat::Information::UserAgent do
    it 'has progname' do
      expect(chat.progname).to eq 'ollama_chat'
    end

    it 'has user_agent' do
      expect(chat.user_agent).to match %r(\Aollama_chat/\d+\.\d+\.\d+\z)
    end
  end

  it 'can show collection_stats' do
    expect(STDOUT).to receive(:puts).with(/Current Collection/)
    expect(chat.collection_stats).to be_nil
  end

  it 'can show info' do
    expect { |b| chat.use_pager(&b) }.to yield_with_args(StringIO)
    expect(chat).to receive(:feedback).
      with(a_string_including('Running ollama_chat version'), output: STDOUT)
    expect(STDOUT).to receive(:puts).with(/Documents database cache/)
    expect(STDOUT).to receive(:puts).with(/Currently selected search engine/)
    expect(STDOUT).to receive(:puts).with(/Current chat model is/)
    expect(STDOUT).to receive(:puts).with(/Session:/)
    expect(STDOUT).to receive(:puts).with(/Current System Prompt/)
    expect(STDOUT).to receive(:puts).with(/💃 Persona:/)
    expect(STDOUT).to receive(:puts).with(/Tools support enabled/)
    expect(STDOUT).to receive(:puts).with(/Runtime Information enabled/)
    expect(chat.info).to be_nil
  end

  it 'can display display_config' do
    expect(chat.config).to receive(:to_s).and_return('test configuration')
    expect { chat.expose(:display_config) }.not_to raise_error
  end

  it 'can show display_chat_help' do
    expect(chat).to receive(:help_message)
    expect(chat.display_chat_help).to be_nil
  end

  it 'can show usage' do
    expect(chat).to receive(:feedback).with(a_string_including('Usage: ollama_chat'))
    expect(chat.usage).to eq 0
  end

  it 'can show  version' do
    expect(chat).to receive(:feedback).with(a_string_including('ollama_chat'))
    expect(chat.version).to eq 0
  end

  it 'can show server version' do
    expect(chat.server_version).to eq '6.6.6'
  end

  it 'can show server URL' do
    expect(chat.server_url).to be_a URI::HTTP
  end

  describe '#client' do
    it 'returns progname and version separated by a space' do
      expect(chat.client).to eq("ollama_chat #{OllamaChat::VERSION}")
    end
  end

  describe '#collection_descriptions' do
    it 'returns a hash of collection name to description' do
      chat::models::Collection.insert(
        name: 'zz_test', description: 'A test collection'
      )
      descs = chat.collection_descriptions
      expect(descs).to be_a(Hash)
      expect(descs['zz_test']).to eq('A test collection')
    end

    it 'returns an empty hash when no collections exist' do
      chat::models::Collection.dataset.delete
      expect(chat.collection_descriptions).to eq({})
    end
  end

  describe '#user' do
    it 'falls back to n/a when user is not set' do
      const_conf_as('OC::OLLAMA::CHAT::USER' => nil)
      expect(chat.user).to eq('n/a')
    end
  end

  describe '#infobar_message' do
    it 'returns a hash from the config' do
      expect(chat.infobar_message).to be_a(Hash)
    end
  end

  describe '#redact_password' do
    it 'redacts the password from a URI with credentials' do
      uri = URI.parse('http://flori:s3cret@host:11434')
      expect(chat.redact_password(uri)).to eq('http://flori:***@host:11434')
    end

    it 'leaves the original URI untouched' do
      uri = URI.parse('http://flori:s3cret@host:11434')
      chat.redact_password(uri)
      expect(uri.password).to eq('s3cret')
    end

    it 'parses a String argument' do
      expect(chat.redact_password('http://flori:s3cret@host:11434')).
        to eq('http://flori:***@host:11434')
    end

    it 'returns URLs without a password unchanged' do
      expect(chat.redact_password(URI.parse('http://host:11434'))).
        to eq('http://host:11434')
    end
  end

  describe '#machine_profile' do
    it 'returns nil when fastfetch is missing' do
      const_conf_as('OC::FASTFETCH' => nil)
      expect(chat.expose(:machine_profile)).to be_nil
      expect(chat.expose(:machine_profile)).to be_nil
    end

    it 'parses fastfetch JSON output' do
      script = asset_tmp_path('tmp/fake_fastfetch')
      File.write(script, <<~SH)
        #!/bin/sh
        echo '[
          {"type":"OS","result":{"name":"Omarchy","versionID":"4.6.1","idLike":"arch"}},
          {"type":"Title","result":{"hostName":"dev","userName":"flori"}},
          {"type":"Kernel","result":{"release":"7.3.8-2-omarchy","architecture":"x86_64"}},
          {"type":"CPU","result":{"cpu":"AMD Ryzen 7 9700X (16)"}},
          {"type":"GPU","result":[
            {"type":"Integrated","name":"Radeon Graphics"},
            {"type":"Discrete","name":"AMD Radeon RX 9070 XT"}
          ]},
          {"type":"WM","result":{"processName":"Hyprland","protocolName":"Wayland"}},
          {"type":"DE","error":"No DE found"},
          {"type":"Memory","result":{"total":67047337984}},
          {"type":"Editor","result":{"exe":"vim","version":"9.2"}},
          {"type":"Packages","result":{"all":1970}},
          {"type":"Chassis","result":{"type":"ITX"}},
          {"type":"Board","result":{"name":"ROG STRIX B650E-I"}},
          {"type":"BIOS","result":{"type":"UEFI","version":"3842"}}
        ]'
      SH
      File.chmod(0o755, script)
      const_conf_as('OC::FASTFETCH' => script.to_path)
      result = chat.expose(:machine_profile)
      expect(result).to include('Omarchy 4.6.1 (arch)')
      expect(result).to include('host: dev')
      expect(result).to include('7.3.8-2-omarchy x86_64')
      expect(result).to include('AMD Ryzen 7 9700X (16)')
      expect(result).to include('AMD Radeon RX 9070 XT')
      expect(result).to include('Hyprland/Wayland (no DE)')
      expect(result).to include(chat.expose(:format_bytes, 67_047_337_984))
      expect(result).to include('vim 9.2')
      expect(result).to include('1970 pkgs')
      expect(result).to include('ITX')
      expect(result).to include('ROG STRIX B650E-I')
      expect(result).to include('UEFI 3842')
    ensure
      script&.delete if defined?(script) && script&.exist?
    end
  end
end
