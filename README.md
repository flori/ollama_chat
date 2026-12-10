# OllamaChat - Ruby Chat Bot for Ollama

## Description

**ollama_chat** is a terminal chat client that connects to an Ollama
server and lets you converse with the LLMs it provides.

## Documentation

Complete API documentation is available at: [GitHub.io](https://flori.github.io/ollama_chat/)

## Installation (gem)

To install **ollama_chat**, you can type

```
gem install ollama_chat
```

in your terminal.

## Upgrading

After `gem update ollama_chat`, the next launch will either
start cleanly or prompt you to fix the config:

1. **Open the config diff.** Run `/config diff`, or wait for
   the automatic `fix_config` prompt if the new version
   introduced required keys. Either way, your `$DIFF_TOOL`
   (default: `vimdiff`) opens with your local `config.yml`
   on one side and the shipped `default_config.yml` on the
   other.
2. **Pull in the changes.** In vimdiff, use `:diffget` to
   copy new or updated keys from the default into your local
   file. Ignore keys you've intentionally overridden.
3. **Reload.** Close the diff tool and answer `y` to the
   "restart?" prompt.
4. **Prompt drift.** If the new version changed any shipped
   prompts, a fingerprint notice lists modified, added, and
   removed prompts. To reconcile your stored prompts with
   the new defaults, run `/prompt sync`. It diffs each
   prompt against the shipped version and lets you decide
   per prompt: adopt the new default, keep your local edit,
   or review the change. After syncing, the fingerprint is
   updated and the nagging stops.

   If you simply want to dismiss the notice without
   syncing, answer `y` to the boot prompt. The fingerprint
   is stored and you won't be asked again.

Your local config is a partial override. Keys you don't
have fall through to the shipped defaults. No migration
script needed.

## Configuration

### Environment Variables

The following environment variables can be used to configure behavior:

#### Ollama Core
- `OLLAMA_URL` - Base URL for Ollama server (default: `http://localhost:11434`)
- `OLLAMA_HOST` - Base hostname for Ollama server (default: `localhost:11434`)
- `OLLAMA_EMBEDDING_URL` - Optional base URL for a dedicated Ollama server used exclusively for embedding operations. When set, the embedding model runs on this host while the chat model stays on `OLLAMA_URL`. Falls back to `OLLAMA_URL` when unset.
- `OLLAMA_SEARXNG_URL` - SearxNG search endpoint URL
- `OLLAMA_CHAT_TTS_URL` - Base URL for the [audio.cpp](https://github.com/0xshug0/audio.cpp) TTS server (default: `http://localhost:8880`)

#### Chat Settings
- `OLLAMA_CHAT_MODEL` - Default model to use (e.g., `llama3.1`)
- `OLLAMA_CHAT_SYSTEM` - Default system prompt file or content
- `OLLAMA_CHAT_COLLECTION` - Default collection for embeddings
- `OLLAMA_CHAT_HISTORY` - Chat history filename
- `OLLAMA_CHAT_USER` - Full name of the chat user
- `OLLAMA_CHAT_DEBUG` - Debug mode toggle (1 = enabled)
- `OLLAMA_CHAT_LOG_CHAT` - Chat log file path (default: `$XDG_STATE_HOME/chat.log`)
- `OLLAMA_CHAT_LOG_DATABASE` - Database log file path (default: `$XDG_STATE_HOME/database.log`)
- `OLLAMA_CHAT_LOG_TAIL_LINES` - Max lines to retain in log files (default: `10000`)

#### Speech Services (ASR)
- `OLLAMA_CHAT_ASR_URL` - Base URL for the ASR (Speech-to-Text) service (default: `http://localhost:8880`)
- `OLLAMA_CHAT_ASR_CONVERT_COMMAND` - Shell command template to convert video to 16 kHz mono PCM WAV; use `%{input}` / `%{output}` as placeholders (default: `ffmpeg -y -i %{input} -vn -acodec pcm_s16le -ar 16000 -ac 1 %{output}`)
- `OLLAMA_CHAT_ASR_MODEL` - ASR model identifier (default: `qwen3-asr-1.7b`)

#### Audio Playback
- `OLLAMA_CHAT_AUDIO_PLAYER_CONFIG` - JSON object with `command`, `frequency`, `bits`, `pause` keys controlling the ffplay-based TTS audio player

#### Invidious (YouTube Proxy)
- `OLLAMA_CHAT_INVIDIOUS_URL` - Base URL for an Invidious instance
- `OLLAMA_CHAT_INVIDIOUS_COMPANION_KEY` - Bearer token for the Invidious companion player API (required when `URL` is set)
- `OLLAMA_CHAT_INVIDIOUS_CAPTION_LANGUAGES` - JSON array of language-code regexes for caption selection priority (default: `["\\Aen\\z","\\Aen-","\\Ade\\z","\\Ade-"]`)

#### Tool Configuration
- `OLLAMA_CHAT_TOOLS_TEST_RUNNER` - Configured test runner for `run_tests` (default: `rspec`)
- `OLLAMA_CHAT_TOOLS_CTAGS_TOOL` - Path to the ctags tool
- `OLLAMA_CHAT_TOOLS_TAGS_FILE` - Location of the tags file
- `OLLAMA_CHAT_TOOLS_JIRA_URL` - Base URL for Jira instance
- `OLLAMA_CHAT_TOOLS_JIRA_USER` - Username for Jira authentication
- `OLLAMA_CHAT_TOOLS_JIRA_API_TOKEN` - API token for Jira authentication
- `OLLAMA_CHAT_TOOLS_JIRA_TWG` - Path to the twg CLI binary
- `OLLAMA_CHAT_TOOLS_SEMAPHORE_SEM_AI` - Path to the sem-ai CLI binary
- `OLLAMA_CHAT_TOOLS_SENTRY_COMMAND` - Path to the sentry binary
- `OLLAMA_CHAT_TOOLS_IMAGE_GENERATOR_URL` - Base URL for ComfyUI server
- `OLLAMA_CHAT_TOOLS_IMAGE_GENERATOR_WORKFLOW` - ComfyUI workflow as JSON string
- `OLLAMA_CHAT_TOOLS_IMAGE_GENERATOR_PROMPT_NODE_ID` - Prompt node ID
- `OLLAMA_CHAT_TOOLS_IMAGE_GENERATOR_FILENAME_PREFIX_NODE_ID` - Filename prefix node ID
- `OLLAMA_CHAT_TOOLS_PIRATEWEATHER_API_KEY` - Pirate Weather API key
- `OLLAMA_CHAT_TOOLS_GHR_URL` - Base URL for GHR API server
- `OLLAMA_CHAT_TOOLS_RUBY_EVAL_IMAGE_TEMPLATE` - Docker image template for `eval_ruby` (default: `ruby:%{version}-alpine`)

#### System & Infrastructure
- `XDG_CONFIG_HOME` - XDG Configuration home directory
- `XDG_CACHE_HOME` - XDG Cache home directory
- `XDG_STATE_HOME` - XDG State home directory
- `PAGER` - Default pager for output
- `EDITOR` - Default text editor
- `BROWSER` - Default web browser
- `DIFF_TOOL` - Tool for diff operations (default: `vimdiff`)
- `DIFF_COMMAND` - Command to generate unified diffs (default: `diff -u --color=always`)
- `KRAMDOWN_ANSI_OLLAMA_CHAT_STYLES` - Custom ANSI styles for Markdown formatting
- `KRAMDOWN_ANSI_STYLES` - Fallback ANSI styles configuration
- `OLLAMA_REDIS_URL` - Redis connection URL for documents (documentrix)
- `OLLAMA_REDIS_EXPIRING_URL` - Optional Redis connection URL for caching

Example usage for `KRAMDOWN_ANSI_OLLAMA_CHAT_STYLES`:

```bash
# Set custom ANSI colors for Markdown output as a JSON object:
export KRAMDOWN_ANSI_OLLAMA_CHAT_STYLES='{"header":["bold","on_color241","white"],"strong":["bold","color76"],"em":["italic","color227"],"code":["bold","color214"]}'
```

## Usage

It can be started with the following arguments:

```
Usage: ollama_chat [OPTIONS]

  -f CONFIG      config file to read
  -l SESSION     load session with name/id SESSION
  -n             create a new session
  -u URL         the ollama base url, OLLAMA_URL
  -m MODEL       the ollama model to chat with, OLLAMA_CHAT_MODEL, ?selector
  -S             open a socket to receive input from ollama_chat_send
  -V             display the current version number and quit
  -h             this help

  Use `?selector` with `-m` or `-l` to filter options. Multiple matches
  will open a chooser dialog.
```

The base URL can be either set by the environment variable `OLLAMA_URL` or it
is derived from the environment variable `OLLAMA_HOST`. The default model to
connect can be configured in the environment variable `OLLAMA_CHAT_MODEL`.

The YAML config file is stored in `$XDG_CONFIG_HOME/ollama_chat/config.yml` and
you can use it for more complex settings.

### The `/input` Command: Advanced Context Injection

The `/input` command is a versatile tool designed to bring external data into
your conversation context. Instead of manually copying and pasting, `/input`
allows you to target files, URLs, or even live system output using powerful
filters.

#### 1. Understanding "Sources"

One of the most powerful aspects of `/input` is its definition of a **source**.
A source isn't just a filename; it can be any of the following:

*   **Local Files**: Standard paths (e.g., `lib/ollama_chat.rb`) or quoted paths
    for those with spaces.
*   **Remote URLs**: Any `http://` or `https://` link. The command will fetch the
    web content and parse it before importing.
*   **Shell Commands (`!`)**: Any source starting with an exclamation mark is
    executed as a shell command, and its **STDOUT** is imported as the content.
    *   *Example*: `/input !ls -la` imports the current directory listing.
    *   *Example*: `/input !git branch` tells the AI which branch you are on.
*   **Audio / Video**: Audio and video files (`.mp3`, `.wav`, `.mp4`, …) are
    automatically converted to 16 kHz mono PCM via `ffmpeg` and transcribed
    by the ASR server (audio.cpp) before import. Use `-l <lang>` to set the
    transcription language.
*   **YouTube URLs**: `youtube.com/watch`, `youtu.be`, and
    `youtube.com/shorts` links are resolved via a configured Invidious
    instance to the video's caption transcript (selected by configured
    language priority), so the text arrives directly without a local ASR
    round-trip.

#### 2. Subcommands

Depending on how you want the AI to "see" the data, you can use different
subcommands:

*   **`import` (Default)**: The standard way to bring content in. It reads the
    source and formats it for the chat.
*   **`path`**: Specifically targets local files to read their raw content.
*   **`summary`**: Instead of importing the whole file, this uses the LLM to
    generate a concise summary first. Use `-w <words>` to control the length
    (default: 100).
*   **`embedding`**: Sends the content directly into your RAG vector database
    rather than the immediate chat window. Use `-c <collection>` for specific
    collections and `-t <tags>` to categorize the data.
*   **`context`**: Uses `ContextSpook` to generate a comprehensive structural dump
    of your project, providing both the architectural skeleton and full file
    contents in a high-density format.

#### 3. The Power of Patterns (`-p`)

By adding the `-p` flag, you can use Unix-style globs to select multiple files
at once.

*   **Interactive Selection**: By default, when using patterns, `ollama_chat` will
    present an interactive menu allowing you to pick exactly which matching
    files you want to import.
*   **Bulk Import (`-a`)**: Use the `-a` (all) flag alongside `-p` to bypass the
    menu and import every file that matches the pattern automatically.

#### 4. Refining the Input

*   **Editing on the Fly (`-e`)**: For the `import` and `path` subcommands, you
    can use the `-e` flag. This opens the content in your default editor,
    allowing you to trim or modify the text before it is sent to the LLM.
*   **Custom Tags**: When embedding, tags allow you to create "slices" of
    knowledge that can be retrieved later based on specific categories.

#### Examples

| Goal | Command |
| :--- | :--- |
| **Import a single file** | `/input path lib/ollama_chat.rb` |
| **Input the output of a command** | `/input !env` |
| **Summarize multiple files (Interactive)** | `/input summary -p "spec/**/*_spec.rb"` |
| **Bulk import all Ruby files in `lib/`** | `/input -p "lib/**/*.rb" -a` |
| **Embed a doc into a specific collection** | `/input embedding -c documentation-v1 "docs/api.md"` |
| **Import and edit a URL's content** | `/input -e https://example.com/guide` |
| **Generate project context for the AI** | `/input context` |

### 🚀 Power User Features

Beyond basic chat, **ollama_chat** includes several advanced systems designed
for high-end AI orchestration and personalization.

#### 1. The Character & Persona Engine
The bot supports a sophisticated roleplay system that goes beyond simple text prompts.

*   **SillyTavern Compatibility (`/character`)**: You can import character
    cards directly from PNG or JSON files. This supports the SillyTavern
    standard, allowing you to load entire personalities—including metadata and
    example dialogues—embedded within an image file.
    *   *Example*: `/character import fluffy.png`
*   **Persona Management (`/persona`)**: Create, duplicate, and export complex
    persona profiles. You can use `/persona play` to activate a personality as
    your default for the session.

#### 2. Intelligent Prompt Engineering (`/prompt suggest`)

Instead of guessing the right prompt, you can let the AI help you write one.
The `suggest` subcommand analyzes your current session history and utilizes
specialized strategies (like `suggest_coding` or `suggest_roleplaying`) to
generate a tailored prompt template for you to refine.

#### 3. Model Profile Orchestration (`/model`)

Avoid the tedious task of re-configuring model parameters every time you
switch. The profile system allows you to manage "Live" vs "Saved" settings:
*   **Saved -> Live**: Apply a pre-configured profile's settings (temperature,
    top\_p, etc.) to your current session using `options to session`.
*   **Live -> Saved**: After fine-tuning your model's behavior during a chat,
    "bake" those live settings into a permanent profile using `options from
    session`.

#### 4. Conversation Archiving (`/conversation summarize`)

Turn your long-form brainstorming sessions into structured documents. The
`/conversation summarize` command distills an entire conversation into a
concise summary, displayed in the pager first, then optionally saved.
*   **Quick View**: Use `-s` for a one-sentence executive summary.
*   **Archiving**: After the summary is displayed, you are prompted for a
    filename to save it as a Markdown file, creating an automatic journal
    of your project's evolution.

#### 5. Context Compaction (`/conversation compact`)

Long sessions inevitably fill up the model's context window. The
`/conversation compact` command summarizes older messages into a single
compact summary while preserving recent exchanges, freeing up space for
continued work.

*   **Token-aware**: The keep-recent budget is derived from the active
    model's context length, so it adapts automatically.
*   **Safe & retryable**: If the LLM summarization fails, the message list
    is left untouched and you can simply retry.
*   **Visible metrics**: After compaction, a report shows summarized
    message count, summary size, and context usage before/after.
*   **Iterative**: Repeated compactions merge into the existing summary
    rather than stacking multiple summary messages.

Run it whenever context usage climbs into the red zone (visible in the
runtime info gauge) — the model stays sharp and the conversation keeps
flowing.

If compaction alone isn't enough, a practical escalation ladder:

1. **`/conversation compact`** — summarize old messages, keep recent tail.
   Try this first; it's the least destructive.
2. **`/conversation report`** → **`/clear`** → **`/input path
    standup.md`** — generate a standup-style report, save it, clear
    the messages, then feed the report back as context. Do this
    before `clean`, because `clean` strips the tool output and
    thinking that make a good report.
3. **`/conversation clean`** — strips tool results, images, and
    thinking content from all messages. More radical, but the
    conversation structure and text remain intact. The emergency
    exit: if context is so stuffed that even a report can't fit,
    `clean` carves out enough room for anything to work again.

#### 6. Conversation Reports (`/conversation report`)

Generate a structured report from your conversation using configurable
prompt templates. The report is displayed in the pager first, then
optionally saved to a file. Particularly useful for daily standup summaries
— run it at the end of the day and save the output for your team sync.

#### 7. Collections & Auto-Retrieval

**ollama_chat** manages RAG knowledge through documentrix-backed
collections. Each collection is a named set of embedded documents
searchable via the `search_knowledge` tool or interactively.

*   **`/collection`**: View stats for the active collection.
*   **`/collection new`**: Interactively create a collection with a
    name, description, and optional glob patterns for auto-embedding.
*   **`/collection edit`**: Update the description or patterns of an
    existing collection.
*   **`/collection list`**: Browse all collections.
*   **`/collection change`**: Switch the active collection.
*   **`/collection rename`**: Rename a collection.
*   **`/collection delete`**: Permanently remove a collection and its
    embedded documents.
*   **`/collection update`**: Re-embed sources whose files have
    changed on disk. `/collection update all` does this for every
    collection.
*   **`/collection clear`**: Remove all records from the active
    collection. `clear tags` and `clear sources` offer finer-grained
    cleanup.
*   **`/collection query`**: Search the active collection with an
    optional LLM rerank (`-r`) and edit mode (`-e`).

**Auto-Retrieval (Triggers)**: On every user message, the input is
embedded and matched against the active persona's memory collection.
Relevant snippets are reranked by the LLM and injected as context
before the model responds. Configure the collection and rerank prompt
per-session with `/session trigger edit`. Toggle the feature with
`/toggle memory_trigger`.

#### 8. Persona Memory

Beyond the persona's static `.md` profile, **ollama_chat** supports
persistent per-persona memory that survives across sessions.

*   **`memorize` / `forget`** tools: The assistant can store or erase
    individual memory entries in the persona's `memory-<name>`
    collection. Each entry is timestamped and searchable.
*   **`/memory dump [file.jsonl]`**: Export the active persona's
    memory collection to a `.jsonl` file for backup or transfer.
*   **`/memory restore [file.jsonl]`**: Import a previously dumped
    `.jsonl` file, appending entries to the target collection.

Use `dump` + `restore` to move persona memory between machines.

#### 9. Think Mode

Hybrid Ollama models (e.g. `qwen3`, `gpt-oss`) support a "thinking"
phase where the model reasons before responding. Use `/think` to cycle
through the levels the active model advertises (typically `off`,
`low`, `high`, `max`). The available levels are fetched from the
model's `/api/show` metadata at selection time; non-hybrid models
hide the command entirely.

*   **`/toggle think_loud`**: Show or hide the `<think>…</think>`
    block in the streamed response.
*   **`/toggle think_strip`**: Strip the thinking block from the
    message list after the response completes.
*   **`compaction.think`** config: Controls whether `/conversation
    compact` passes the think level to the summarization call
    (default: `'auto'` — inherits the session's current setting).

### Using a Persona

You can import a persona profile from a Markdown file and load it into the
current session. The persona's content is then interpolated into the system
prompt (which defaults to `"%{persona}"`) as `%{persona}`. You can set your own
system prompts and interpolate the persona like this:

```
You are a helpful assistant.

%{persona}
```

The following interaction demonstrates how to import a persona file, activate
it, and start the conversation:

```
$ ollama_chat
Connecting to llama3.1@http://localhost:11434 now…
Type /help to display the chat help.
📨 user:
/persona import config/sherlock.md
# (Prompts for name: "sherlock")
Persona 'sherlock' imported successfully.
📨 user:
/persona
# (Select 'sherlock' from the list to be impersonated by the assistant)
📨 user:
Good morning.
📨 assistant:
Ah, good morning, my dear fellow! It is a pleasure to make your acquaintance. I
am Sherlock Holmes, the renowned detective, and this is my trusty sidekick, Dr.
Watson. Please, have a seat, and tell us about the nature of your visit. What
seems to be the problem that has brought you to our humble abode at 221B Baker
Street?
```

### Using a multimodal model

This example shows how an image like this can be sent to the LLM for multimodal
analysis:

![cat](spec/assets/kitten.jpg)

```
$ ollama_chat -m llava-llama3
Model with architecture llama found.
Connecting to llava-llama3@http://localhost:11434 now…
Type /help to display the chat help.
📸 user> What's on this image? ./spec/assets/kitten.jpg
📨 assistant:
The image captures a moment of tranquility featuring a young cat. The cat,
adorned with gray and white fur marked by black stripes on its face and legs,
is the central figure in this scene. Its eyes, a striking shade of blue, are
wide open and directed towards the camera, giving an impression of curiosity or
alertness.

The cat is comfortably nestled on a red blanket, which contrasts vividly with
its fur. The blanket, soft and inviting, provides a sense of warmth to the
image. In the background, partially obscured by the cat's head, is another
blanket of similar red hue. The repetition of the color adds a sense of harmony
to the composition.

The cat's position on the right side of the photo creates an interesting
asymmetry with the camera lens, which occupies the left side of the frame. This
visual balance enhances the overall composition of the image.

There are no discernible texts or other objects in the image. The focus is
solely on the cat and its immediate surroundings. The image does not provide
any information about the location or setting beyond what has been described.
The simplicity of the scene allows the viewer to concentrate on the main
subject - the young, blue-eyed cat.
```

### Using `ollama_chat_send` to send input to a running `ollama_chat`

You can do this from the shell by pasting into the `ollama_chat_send`
executable.

```
$ echo "Why is the sky blue?" | ollama_chat_send
```

To send a text from inside a `vim` buffer, you can use a function/leader like
this:

```
map <leader>o :<C-U>call OllamaChatSend(@*)<CR>

function! OllamaChatSend(input)
  let input = "Take note of the following code snippet (" . &filetype . ") **AND** await further instructions:\n\n```\n" . a:input . "\n```\n"
  call system('ollama_chat_send', input)
endfunction
```

#### Advanced Parameters for `ollama_chat_send`

The `ollama_chat_send` command now supports additional parameters to enhance
functionality:

- **Terminal Input (`-t`)**: Sends input as terminal commands, enabling special
  commands like `/input`.

  ```bash
  $ echo "/input https://example.com/some-content" | ollama_chat_send -t
  ```

- **Wait for Response (`-r`)**: Enables two-way communication by waiting for
  and returning the server's response.

  ```bash
  $ response=$(echo "Tell me a joke." | ollama_chat_send -r)
  $ echo "$response"
  ```

- **Source Parsing (`-p`)**: Enables automatic parsing of URLs, file paths, and
  similar tokens in input content. When enabled, the system will attempt to
  resolve and include external resources.

  ```bash
  $ echo "Visit https://example.com for more info" | ollama_chat_send -p
  ```

- **Working Directory (`-d`)**: Specifies the working directory used to derive
  the Unix socket file path. When the ollama chat configuration is set to use
  a working directory dependent socket (via `working_dir_dependent_socket: true`),
  this option determines the base path for socket naming. If not specified, the
  current working directory is assumed.

  ```bash
  $ echo "Hello world" | ollama_chat_send -d /tmp/my_working_dir -r
  ```

- **Edit Content (`-e`)**: Opens the input content in the configured editor
  before sending. This is useful for refining the message or adding more
  context.

  ```bash
  $ echo "Draft message..." | ollama_chat_send -e
  ```

- **File Format (`-F`)**: When using edit mode, specify a file extension to
  enable syntax highlighting in your editor (e.g., `rb` for Ruby, `md` for
  Markdown).

  ```bash
  $ echo "def hello; end" | ollama_chat_send -e -F rb
  ```

- **Help (`-h` or `--help`)**: Displays usage information and available options.

  ```bash
  $ ollama_chat_send -h
  ```

These parameters provide greater flexibility in how you interact with
`ollama_chat`, whether from the command line or integrated tools like `vim`.

### Using `ollama_chat_log` to Inspect Application Logs

OllamaChat produces structured JSON logs that capture every tool execution,
conversation state, and internal event. The `ollama_chat_log` utility allows you
to filter, colorize, and tail these logs in real-time, displaying the full
structured data payload by default.

#### Basic Usage

By default, `ollama_chat_log` reads the current session's log file located at
`~/.local/state/ollama_chat/chat.json` (or wherever the default points).

```bash
# Show the last 10 log entries
$ ollama_chat_log

# Show the last 50 entries
$ ollama_chat_log -n 50
```

#### Real-time Tailing

Use the `-f` flag to follow the log file as new entries are appended, similar to
`tail -f`.

```bash
$ ollama_chat_log -f
```

#### Filtering Logs with `-m`

The `-m` flag allows you to filter logs based on nested JSON paths using dot
notation. You can match for key presence or substring matches within values.

- **Key Presence**: `-m "data.tool"` (shows only logs that have a `tool` key)
- **Substring Match**: `-m "data.tool=read_file"` (shows logs where the tool is `read_file`)
- **Nested Paths**: `-m "data.function.name=patch_file"`
- **Regexp Match**: `-m "data.tool=^(write_file|patch_file)$"`

You can chain multiple `-m` flags together. All patterns must match for a log
entry to be displayed (AND logic).

```bash
# Show only successful file reads
$ ollama_chat_log -m "data.tool=read_file" -m "level=info"

# Follow and watch for specific tool executions
$ ollama_chat_log -f -m "data.tool=execute_grep"
```

## Available Tools

The assistant can interact with the system using a variety of tools to gather
context, manipulate files, and retrieve external information.

| Category | Tools | Description |
| :--- | :--- | :--- |
| **Filesystem** | `read_file`, `write_file`, `patch_file`, `delete_file`, `move_file`, `list_directory`, `execute_grep`, `execute_shell` | Read, write, and search files within allowed directories; run shell commands as a last resort. |
| **Ruby/Dev** | `resolve_tag`, `execute_ri`, `lookup_gem_path`, `run_tests`, `eval_ruby` | Introspect Ruby code, check documentation, and run test suites. |
| **Web/External** | `search_web`, `get_url`, `browse`, `get_rfc`, `get_cve`, `get_endoflife`, `get_ghr`, `get_jira_issue`, `execute_jira_twg`, `execute_sem_ai`, `execute_sentry` | Access the internet, fetch specific URLs, and look up technical standards; run Jira CLI queries via `twg`, Semaphore CI/CD commands via `sem-ai`, and Sentry issue commands via `sentry`. |
| **System/Util** | `get_time`, `get_location`, `get_current_weather`, `generate_password`, `compute_bmi`, `roll_dice` | General utility functions for time, location, and simple calculations. |
| **Editor/Clip** | `copy_to_clipboard`, `paste_from_clipboard`, `paste_into_editor`, `open_file_in_editor` | Bridge the gap between the chat and the system clipboard or editor. |
| **Knowledge** | `search_knowledge`, `lookup_group`, `memorize`, `forget` | Semantic search for specific snippets, retrieving prior message groups by UUID, and per-persona persistent memory. |
| **Multimodal** | `generate_image` | Generate images via a local ComfyUI server. |

***Note on Knowledge Tools**: Use `search_knowledge` for low-token
semantic discovery. For comprehensive project context, use the
`/input context` command instead of loading files into the tool
call context window.*

## Command Reference

Commands not covered in the Power User sections above:

| Command | Purpose |
| :--- | :--- |
| `/session list` | Browse saved sessions (search by name or ID) |
| `/session new` / `change` / `previous` | Create, switch, or return to the previous session |
| `/session rename` / `delete` / `duplicate` | Manage existing sessions |
| `/session model options change` | Apply a model options profile to the session |
| `/session trigger edit` | Configure the auto-retrieval collection and rerank prompt |
| `/toggle <name>` | Toggle a feature switch (markdown, stream, voice, think_loud, think_strip, embedding, memory_trigger, context_manifest, location, runtime_info) |
| `/tools` | Interactively enable or disable tool functions |
| `/tools on` / `off` | Globally activate or deactivate all tools |
| `/favourite <type>` | Toggle favourites for models, prompts, system prompts, personae, or suggestions |
| `/config diff` | Open a vimdiff between your `config.yml` and the shipped defaults |
| `/config env` | Display `OC` const_conf settings as a styled tree |
| `/context_format` | Switch context output between JSON and TOON |
| `/restart` | Restart the application in-place |
| `/reconnect` | Reconnect to the Ollama server |
| `/voice` | Change the TTS voice output settings |
| `/document_policy` | Select the document scanning policy |

## External Dependencies

**ollama_chat** invokes several external executables at runtime. Most are
optional and only required for specific features; the app degrades gracefully
when they are absent.

### Always Available

| Executable | Purpose |
| :--- | :--- |
| `sh` | Shell executor tool (`execute_shell`) |
| `which` | Detecting optional executables on `$PATH` |
| `git` | Runtime info (branch, SHA, remote origin) |

### Editor & Diff

| Executable | Purpose | Fallback |
| :--- | :--- | :--- |
| `vim` | Editor integration (`/vim`, `open_file_in_editor`) | `vi` |
| `vimdiff` | Interactive diff (`patch_file`, `/config diff`) | `$DIFF_TOOL` env var |
| `diff` | Unified diff generation | `$DIFF_COMMAND` env var |
| `less` / `more` | Pager fallback | `$PAGER` env var |

### Optional Feature Dependencies

| Executable | Feature | Notes |
| :--- | :--- | :--- |
| `ffplay` | TTS audio playback | Part of **FFmpeg**; required only when `voice.handler` is `OllamaChat::TTS`; the TTS backend is [audio.cpp](https://github.com/0xshug0/audio.cpp) |
| `say` | macOS system TTS | Required only when `voice.handler` is `OllamaChat::Say` (macOS only) |
| `ctags` | Symbol resolution | Part of **Exuberant Ctags** or **Universal Ctags**; required for `resolve_tag` tool |
| `twg` | Jira / Teamwork Graph CLI | Required for `execute_jira_twg` and `get_jira_issue` tools |
| `sem-ai` | Semaphore CI/CD CLI | Required for `execute_sem_ai` tool; shares `~/.sem.yaml` with the legacy `sem` CLI |
| `sentry` | Sentry CLI ([cli.sentry.dev](https://cli.sentry.dev/)) | Required for `execute_sentry` tool; browser-based auth via `sentry auth` |
| `pandoc` | EPUB document parsing | Part of **Pandoc**; used when importing `.epub` files |
| `gs` | PDF compression | Part of **Ghostscript**; used when parsing PDFs |
| `ctc` / `pbcopy` / `wl-copy` | Clipboard copy | `ctc` (default), `pbcopy` (macOS), `wl-copy` (Wayland); configurable via `copy:` in `config.yml` |
| `pfc` / `pbpaste` / `wl-paste` | Clipboard paste | `pfc` (default), `pbpaste` (macOS), `wl-paste` (Wayland); configurable via `paste:` in `config.yml` |
| `open` / `xdg-open` | Open URLs in browser | macOS / Linux respectively; used by `browse` tool |
| `rspec` | Test runner | Required for `run_tests` tool (configurable via `$OLLAMA_CHAT_TOOLS_TEST_RUNNER`) |
| `docker` | Ruby sandbox | Required for `eval_ruby` tool |
| `ruby` | Syntax checker | Used by `syntax_checkers.ruby` (`ruby -wc`) |
| `node` | Syntax checker | Used by `syntax_checkers.node` (`node --check`) |
| `python3` | Syntax checker | Used by `syntax_checkers.python` (`python3 -m py_compile`) |
| `bash` | Syntax checker | Used by `syntax_checkers.bash` (`bash -n`) |

### Example Installation (Debian / Ubuntu)

```bash
# Core (usually already present)
sudo apt install git vim vimdiff diff

# TTS (audio.cpp handler)
sudo apt install ffmpeg

# Clipboard
# ctc is a small helper; see the project README or install from source

# Document parsing
sudo apt install pandoc ghostscript

# Symbol resolution
sudo apt install universal-ctags

# eval_ruby
sudo apt install docker.io
```

## Download

The homepage of this app is located at

* https://github.com/flori/ollama_chat

## Author

<b>OllamaChat</b> was written by [Florian Frank](mailto:flori@ping.de)

## License

This software is licensed under the [MIT License](./LICENSE).
