# Computes a 4-hex truncated SHA256 hash of a single line of text.
#
# The hash is the canonical anchor for `patch_file` boundary
# verification. Both `read_file` (line prefix) and `patch_file`
# (verification) call this helper, so the chomp + truncate logic
# lives in exactly one place.
#
# @example
#   OllamaChat::Utils::LineHash.for("def foo\n")
#   # => "a3f2"
require 'digest'

module OllamaChat::Utils::LineHash
  module_function

  # Returns the 4-hex truncated SHA256 of the chomped line content.
  #
  # Chomping is the canonical form: a trailing-newline-less last
  # line hashes identically to an interior identical line.
  #
  # @param line [String] a single line of text (with or without
  #   trailing newline)
  # @return [String] 4 lowercase hex characters
  def for(line)
    Digest::SHA256.hexdigest(line.chomp)[0, 4]
  end
end
