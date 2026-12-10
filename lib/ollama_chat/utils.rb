# A module that provides utility classes and methods for the OllamaChat
# application.
#
# The Utils module serves as a namespace for various helper components that
# support the core functionality of OllamaChat. It contains implementations for
# caching, interactive selection, content fetching, and file argument handling
# that are used throughout the application to provide robust and user-friendly
# features.
module OllamaChat::Utils
end

require 'ollama_chat/utils/redact'
require 'ollama_chat/utils/analyze_directory'
require 'ollama_chat/utils/audio_player'
require 'ollama_chat/utils/backup'
require 'ollama_chat/utils/cache_fetcher'
require 'ollama_chat/utils/chooser'
require 'ollama_chat/utils/excon_logger'
require 'ollama_chat/utils/fetcher'
require 'ollama_chat/utils/json_jsonl_io'
require 'ollama_chat/utils/line_hash'
require 'ollama_chat/utils/log_rotation'
require 'ollama_chat/utils/log_viewer'
require 'ollama_chat/utils/ordered_queue'
require 'ollama_chat/utils/path_completer'
require 'ollama_chat/utils/path_validator'
require 'ollama_chat/utils/png_metadata_extractor'
require 'ollama_chat/utils/strip_ansi'
require 'ollama_chat/utils/tag_resolver'
require 'ollama_chat/utils/utf8_converter'
require 'ollama_chat/utils/value_formatter'
