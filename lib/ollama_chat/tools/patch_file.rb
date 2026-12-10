# A tool for proposing changes to a file through an interactive diff session.
#
# This tool allows the assistant to propose specific line-range replacements.
# The resulting content is written to a temporary file and opened in a diff
# tool (e.g., vimdiff) alongside the original file, enabling the user to
# selectively apply changes.
class OllamaChat::Tools::PatchFile
  include OllamaChat::Tools::Concern
  include OllamaChat::Utils::PathValidator

  # @return [String] the registered name for this tool
  def self.register_name = 'patch_file'

  # The tool method creates and returns a tool definition for applying patches
  # to files via line-range replacements.
  #
  # @return [Ollama::Tool] a tool definition for patching content in files
  def tool
    Tool.new(
      type: 'function',
      function: Tool::Function.new(
        name:,
        description: <<~EOT,
          Patch applicator – Proposes changes to an existing file by
          replacing specific line ranges. The tool applies these
          replacements in memory and launches an interactive diff
          session (e.g., vimdiff) between the original and the
          proposed version. Path of the file must be given, existing,
          and be allowed.

          Multi-edit application: Edits are applied **bottom-up**
          (highest `start_line` first). All line numbers must
          reference the original file; earlier edits in the list do
          not shift the line positions of later ones.

          LINE HASHES: Every line in a `read_file` result with
          `line_numbers: true` carries a 4-hex content hash in its
          prefix (e.g. `666: a3f2: def foo`). Copy `start_hash`
          (and `end_hash` for multi-line edits) from the prefix of
          the lines you are replacing. The tool recomputes each hash
          from disk before opening the diff and rejects the patch if
          any boundary is stale. Partial reads yield usable anchors —
          no full file read required.

          SYNTAX CHECK: After a successful patch, the tool
          automatically runs a language-appropriate syntax check
          (e.g. `ruby -wc` for `.rb` files) and reports any errors
          or warnings in the result message. You do NOT need to
          invoke a separate syntax-check command afterwards; trust
          the tool's own report.
        EOT
        parameters: Tool::Function::Parameters.new(
          type: 'object',
          properties: {
            path: Tool::Function::Parameters::Property.new(
              type: 'string',
              description: <<~EOT,
                The path to the file to patch. Allowed directories:
                #{allowed_paths.map(&:inspect).join(', ')}
              EOT
            ),
            edits: Tool::Function::Parameters::Property.new(
              type: 'array',
              description: <<~EOT,
                A list of edits. Each edit must contain start_line,
                start_hash, and text. Set `text` to null to delete the
                line range without replacement. end_line and end_hash
                are optional (default to start_line and start_hash).
              EOT
              items: Tool::Function::Parameters::Property.new(
                type: 'object',
                description: <<~EOT,
                  An edit block containing the line range and replacement text
                EOT
                 properties: {
                   start_line: Tool::Function::Parameters::Property.new(
                     type: 'integer', description: '1-indexed start line'
                   ),
                   start_hash: Tool::Function::Parameters::Property.new(
                     type: 'string',
                      description: '4-hex content hash of the start line, ' +
                        'copied from the read_file prefix'
                   ),
                   end_line: Tool::Function::Parameters::Property.new(
                     type: 'integer',
                     description: '1-indexed end line (defaults to start_line)'
                   ),
                   end_hash: Tool::Function::Parameters::Property.new(
                     type: 'string',
                      description: '4-hex content hash of the end line, ' +
                        'copied from the read_file prefix ' +
                        '(defaults to start_hash)'
                   ),
                   text: Tool::Function::Parameters::Property.new(
                     type: 'string',
                     description: 'The replacement text. Set to null to delete the range.'
                   ),
                 },
               )
            ),
          },
          required: %w[path edits]
        )
      )
    )
  end

  # Processes a tool call to initiate a file patch review session.
  #
  # @param tool_call [Ollama::Tool::Call] the tool call containing function details
  # @param opts [Hash] additional options
  #
  # @return [String] a JSON string containing the result of the operation
  def execute(tool_call, **opts)
    args   = tool_call.function.arguments

    edits = args.edits or
      raise OllamaChat::ToolFunctionArgumentError,
      'require edits to patch file path with'
    edits.is_a?(Array) or
      raise OllamaChat::ToolFunctionArgumentError,
      'edits needs to be an array of edits'
    edits = edits.map(&:to_h)
    edits.each_with_index do |e, i|
      e[:start_hash] or raise OllamaChat::ToolFunctionArgumentError,
        "Edit ##{i + 1} is missing start_hash — " \
        "read the file with line_numbers: true first"
    end

    path = args.path.full? or
      raise OllamaChat::ToolFunctionArgumentError,
      'require path to file to be patched'

    path = assert_valid_path(
      path,
      tool_config.allowed?,
      check: :file
    )

    content         = path.read
    patched_content = apply_edits(content, edits)

    if checker = chat.syntax_checker_for(path)
      pre_check = Tempfile.create(
        [ path.basename.sub_ext('').to_s, path.extname ]
      ) do |f|
        f.write(patched_content)
        f.flush
        chat.run_syntax_check(checker, f.path)
      end
      if pre_check&.dig(:status) == 'fail' &&
         !chat.confirm?(prompt: 'Syntax error — patch anyway? (p)', yes: ?p, timeout: 10)
        raise OllamaChat::ToolFunctionArgumentError,
          "Pre-flight syntax check failed; patch rejected. " \
          "Fix the errors and retry.\n#{pre_check[:output]}"
      end
    end

    result = apply_patch(path, patched_content)

    chat.log(:info, "File patched", data: {
      tool: name, path: path.to_s, success: result[:success], edits:
    })

    message =
      if result[:success]
        "Successfully applied patch to #{path.to_s.inspect}."
      elsif result.key?(:patch_feedback)
        if msg = result.delete(:patch_feedback)
          <<~EOT
            User rejected the patch to file #{path.to_s.inspect} for reason:

            #{msg.inspect}
          EOT
        else
          <<~EOT
            User accepted the patch to file #{path.to_s.inspect}. **NEVER** call
            the tool function with this patch again, as it has already been
            applied successfully!
          EOT
        end
      else
        "Failed to apply patch to file #{path.to_s.inspect}."
      end

    syntax_check = nil
    if result[:success] && (checker = chat.syntax_checker_for(path))
      check = chat.run_syntax_check(checker, path)
      syntax_check = check if check &&
        (check[:status] == 'fail' || check[:output] != '')
    end
    if syntax_check
      case syntax_check[:status]
      when 'fail'
        message = "#{message} — ❌ Syntax error detected"
      when 'pass'
        if warning = syntax_check[:output].lines.first&.chomp
          message = "#{message} — ⚠️ #{warning}"
        end
      end
    end

    mtime = path.mtime.iso8601(0)

    (result | {
      path:         path.to_s,
      message:      ,
      mtime:        ,
      syntax_check: ,
    }).compact.to_json

  rescue => e
    chat.log(:error, e, data: { tool: name, path: path.to_s })
    {
      error:     e.class,
      success:   false,
      message:   "Failed to apply patch to file #{path.to_s.inspect}: #{e.message}",
      edits:     defined?(edits) ? edits : nil,
    }.compact.to_json
  end

  private

  # Applies range-based edits in reverse order to a file's content.
  #
  # @param content [String] The raw content of the file
  # @param edits [Array<Hash>] A list of edit objects containing :start_line,
  #   :end_line, and :text
  #
  # @return [String] The resulting content after all replacements
  def apply_edits(content, edits)
    lines = content.lines(chomp: true)

    # 1. Validation & Overlap Check
    validate_and_check_overlaps!(edits, lines.size)

    # 2. Boundary hash verification (before any modification)
    verify_boundary_hashes!(lines, edits)

    # 3. Application (Reverse order to preserve indices)
    sorted_edits = edits.sort_by { -_1[:start_line] }

    sorted_edits.each do |edit|
      # Initial range boundaries
      s_idx = edit[:start_line] - 1
      e_idx = edit[:end_line] - 1

      lines[s_idx..e_idx] = edit[:text].nil? ? [] : [edit[:text]]
    end

    lines * ?\n
  end

  # Validates the provided edits and checks for overlapping line ranges.
  #
  # @param edits [Array<Hash>] The edits to validate
  # @param file_size [Integer] The total number of lines in the file
  # @raise [OllamaChat::ToolFunctionArgumentError] if edits are invalid or
  #   overlapping
  def validate_and_check_overlaps!(edits, file_size)
    edits.each_with_index do |e, i|
      e[:start_line] or raise OllamaChat::ToolFunctionArgumentError,
        "Edit ##{i + 1} is missing a start_line"
      e[:end_line] ||= e[:start_line]
      e.key?(:text) or raise OllamaChat::ToolFunctionArgumentError,
        "Edit ##{i + 1} is missing the text key; set it to null to delete"
      if e[:start_line] < 1 || e[:end_line] > 1 && e[:end_line] > file_size || e[:start_line] > e[:end_line]
        raise OllamaChat::ToolFunctionArgumentError,
          "Invalid range for edit ##{i + 1}: lines #{e[:start_line]}-#{e[:end_line]} (File size: #{file_size})"
      end
    end

    # O(n**2) check is fine since 'edits' array is typically very small
    edits.each_with_index do |e1, i|
      edits[(i + 1)..-1].each do |e2|
        if e1[:start_line] <= e2[:end_line] && e2[:start_line] <= e1[:end_line]
          raise OllamaChat::ToolFunctionArgumentError,
            "Overlapping search blocks detected: lines "\
            "#{e1[:start_line]}-#{e1[:end_line]} and #{e2[:start_line]}-#{e2[:end_line]}"
        end
      end
    end
  end

  # Verifies that the boundary hashes supplied in each edit match
  # the current content of the file. Called after overlap validation
  # but before any line is modified, so a stale anchor rejects the
  # patch before the diff tool opens.
  #
  # @param lines [Array<String>] the file content split into chomped
  #   lines
  # @param edits [Array<Hash>] the edits with :start_hash and
  #   :end_hash
  # @raise [OllamaChat::ToolFunctionArgumentError] if a line is
  #   out of range or a boundary hash does not match
  def verify_boundary_hashes!(lines, edits)
    edits.each_with_index do |edit, i|
      edit[:end_hash] ||= edit[:start_hash]
      [[edit[:start_line], edit[:start_hash]],
       [edit[:end_line],   edit[:end_hash]]].each do |(ln, expected)|
        line = lines[ln - 1]
        raise OllamaChat::ToolFunctionArgumentError,
          "Line #{ln} out of range (file has #{lines.size} lines) " \
          unless line
        next unless expected
        actual = OllamaChat::Utils::LineHash.for(line)
        raise OllamaChat::ToolFunctionArgumentError,
          "Hash mismatch at line #{ln} (edit ##{i + 1}): expected " \
          "#{expected}, found #{actual}. File changed since your read " \
          "— re-read the region and retry." unless actual == expected
      end
    end
  end

  # Computes the MD5 digest of the file located at the given path.
  #
  # @param path [Pathname] The path to the file
  # @return [String] The MD5 digest of the file
  def digest(path)
    Digest::MD5.file(path)
  end

  # Launches an interactive diff session to apply proposed changes.
  #
  # @param chat [OllamaChat::Chat] The chat instance
  # @param path [Pathname] The path to the file being patched
  # @param content [String] The proposed patched content
  # @return [Hash] The result of the patch application
  def apply_patch(path, content)
    old_digest = digest(path)
    diff_tool  = OC::DIFF_TOOL? or raise 'Diff tool not defined in env var DIFF_TOOL'
    File.exist?(diff_tool) or raise "Diff tool #{diff_tool.inspect} does not exist"
    result      = { success: false }
    basename    = [ path.basename.sub_ext(''), path.extname.full? ].compact.map(&:to_s)
    backup_path = nil
    chat.speak(
      "You can review the patch for the file #{path.basename} now!",
      background: true
    )
    chat.edit_text_block(content, basename:) do |patched|
      cmd = [ diff_tool, path, patched.path ].map(&:to_s)
      backup_path = perform_backup path
      if system(*cmd)
        if result[:success] = $?.success?
          if digest(path) == old_digest
            msg = chat.ask?(
              prompt: 'Give a reason for why the patch was rejected: (C-c ⇒ Accept.) '
            )
            result[:patch_feedback] = msg
          end
          if result[:patch_feedback]
            backup_path.delete
          else
            result[:backup_path] = backup_path
          end
          result[:success] &&= !result[:patch_feedback]
        end
      end
    end
    result
  end

  self
end.register
