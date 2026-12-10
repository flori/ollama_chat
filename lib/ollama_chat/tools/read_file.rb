# A tool for reading file content safely.
#
# This tool allows the chat client to read the contents of a file on the local
# filesystem. It integrates with the Ollama tool calling system to provide
# file reading capabilities to the language model.
#
# The tool validates the file path against allowed directories and returns
# the file contents as JSON.
class OllamaChat::Tools::ReadFile
  include OllamaChat::Tools::Concern
  include OllamaChat::Utils::PathValidator

  # @return [String] the registered name for this tool
  def self.register_name = 'read_file'

  # Creates and returns a tool definition for reading file content.
  #
  # This method constructs the function signature that describes what the tool
  # does, its parameters, and required fields.
  #
  # @return [Ollama::Tool] a tool definition for reading file content
  def tool
    Tool.new(
      type: 'function',
      function: Tool::Function.new(
        name:,
        description: <<~EOT,
          File reader – Returns raw text from path if it’s within
          allowed directories. No side effects; useful for inspecting
          config or source files. You can optionally specify a line
          range to read. When `line_numbers: true`, each line is
          prefixed with its number and a 4-hex content hash (e.g.
          `666: a3f2: def foo`). The hash is the anchor for
          `patch_file` — copy it from the read output to verify the
          file hasn’t changed on disk. Partial reads yield usable
          anchors, so read only the region you need.
        EOT
        parameters: Tool::Function::Parameters.new(
          type: 'object',
          properties: {
            path: Tool::Function::Parameters::Property.new(
              type: 'string',
              description: <<~EOT,
                The path to the file to read. Allowed directories:
                #{allowed_paths.map(&:inspect).join(', ')}
              EOT
            ),
            start_line: Tool::Function::Parameters::Property.new(
              type: 'integer',
              description: 'The line number to start reading from (1-indexed)'
            ),
            end_line: Tool::Function::Parameters::Property.new(
              type: 'integer',
              description: 'The line number to stop reading at (1-indexed)'
            ),
            line_numbers: Tool::Function::Parameters::Property.new(
              type: 'boolean',
              description: <<~EOT
                Whether to prefix each line with its line number and
                content hash, e.g.
                "666: a3f2: The line content…"
                (default: #{!!tool_config.line_numbers?})
              EOT
            )
          },
          required: %w[path]
        )
      )
    )
  end

  # Executes the file reading operation.
  #
  # This method reads the content of the specified file after validating the
  # path against allowed directories. It returns the file contents as a JSON
  # string.
  #
  # @param tool_call [OllamaChat::Tool::Call] the tool call object containing function details
  # @param opts [Hash] additional options
  #
  # @return [String] the file content as a JSON string containing `path` and `content` keys
  # @return [String] an error message as a JSON string if the operation fails
  # @raise [JSON::ParserError] if the result cannot be serialized to JSON
  def execute(tool_call, **opts)
    args   = tool_call.function.arguments

    start_line   = args.start_line.full?
    end_line     = args.end_line.full?
    line_numbers = args.line_numbers
    line_numbers.nil? and line_numbers = !!tool_config.line_numbers?
    full_read = line_numbers && !start_line && !end_line

    path                = assert_valid_path(args.path, tool_config.allowed?, check: :file)
    full_content        = path.read
    content, line_count = extract_range(full_content, start_line, end_line, line_numbers:)
    es                  = OllamaChat::TokenEstimator.estimate(content)
    message             = "Read #{es.tokens_formatted} (#{es.bytes_formatted}) from #{path.to_s.inspect}."

    prune_history(path) if full_read

    chat.log(:info, "File read", data: {
      tool: name, path: path.to_s, bytes: es.bytes_formatted, tokens: es.tokens_formatted
    })

    {
      path:         ,
      content:      ,
      mtime:        path.mtime.iso8601(0),
      start_line:   ,
      end_line:     ,
      line_numbers: ,
      line_count:   ,
      message:      ,
    }.compact.to_json
  rescue => e
    chat.log(:error, e, data: { tool: name, path: args.path })
    {
      error:      e.class,
      path:       e.ask_and_send(:path),
      message:    "Failed to read file: #{e.message}",
      start_line: ,
      end_line:   ,
    }.to_json
  end

  private

  # Extracts a specific range of lines from the provided string content.
  #
  # @param content [String] the source text to extract lines from.
  # @param start_line [Integer, nil] the 1-indexed starting line number.
  # @param end_line [Integer, nil] the 1-indexed ending line number.
  # @param line_numbers [Boolean] whether to prefix lines with their index.
  # @return [String] the extracted substring containing the requested line range.
  def extract_range(content, start_line, end_line, line_numbers: false)
    s = start_line || 1
    e = end_line || Float::INFINITY

    return +'' if e < s

    total_line_count = content.each_line.count if line_numbers

    new_content = +''
    content.each_line.each_with_index do |line, index|
      ln = index + 1
      next if ln < s

      if line_numbers
        new_content << "#{ln}: #{OllamaChat::Utils::LineHash.for(line)}: #{line}"
      else
        new_content << line
      end

      break if ln >= e
    end
    return new_content, total_line_count
  end

  # Prunes stale `read_file` results from the conversation history after
  # a successful full read (line-numbered, no range). This removes
  # previously-read snapshots of the same path that could confuse the
  # model with outdated line numbers during `patch_file`. The original
  # content is replaced with a placeholder stub; `line_count` is
  # preserved so the model retains file-length context.
  #
  # @param path [Pathname] the canonical path of the freshly read file
  def prune_history(path)
    chat.messages.each_message(tool: true, role: 'user') do |m|
      m.tool_name == name or next
      content = m.content.to_s
      content_json =
        begin
          JSON.parse(content)
        rescue JSON::ParserError => e
          chat.log(:error, e)
          next
        end
      content_json['path'] == path.to_path or next
      new_content = '(Pruned because of subsequent read_file calls)'
      content_json['content'] = new_content
      content_json['message'].present? and
        content_json['message'] += ' (%s)' % new_content
      content_json.delete('checksum')
      m.content = JSON.generate(content_json)
    end
  end

  self
end.register
