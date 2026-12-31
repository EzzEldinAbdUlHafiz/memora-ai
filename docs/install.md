# Install

From an empty computer to a recording on your phone. Written for Windows, where it was done; the
backend commands are the same on Linux and macOS.

Nothing here costs money. Expect about 8 GB of downloads in total.

| Part | Time | Needed for |
| --- | --- | --- |
| [1. Backend](#1-backend) | 15 minutes | everything |
| [2. Speech engine](#2-speech-engine) | 10 minutes plus a 2.5 GB download | transcription |
| [3. Phone app](#3-phone-app) | 30 minutes, mostly the first build | recording |
| [4. Connect Claude](#4-connect-claude) | 5 minutes | summaries, goals, tasks, decisions |

## What the computer needs

- **Memory: 8 GB at the very least, 16 GB to be comfortable.** The speech model alone uses up to
  3.4 GB. On an 8 GB laptop, close other programs before starting it.
- **Disk:** about 10 GB free.
- **No graphics card needed.** Everything below runs on the processor.

## 1. Backend

Install these first:

- [uv](https://docs.astral.sh/uv/) (it also installs the right Python)
- [Docker Desktop](https://www.docker.com/products/docker-desktop/), and start it
- [ffmpeg](https://ffmpeg.org/download.html) is not required; audio is decoded by the backend itself

Then, in `backend/`:

```bash
uv sync
uv run memora init                 # writes .env with random passwords; run once
docker compose up -d --wait        # PostgreSQL on 127.0.0.1:5440
uv run memora migrate              # creates the database tables
uv run pytest                      # 61 tests should pass
```

If `docker compose` says it is not a docker command, your Docker has the older tool: use
`docker-compose up -d --wait` instead.

`.env` holds the database passwords. Never commit it or paste it anywhere.

## 2. Speech engine

Two downloads, placed in a `.memora` folder in your home directory:

| What | Where it goes |
| --- | --- |
| [audio.cpp v0.9.9](https://github.com/0xShug0/audio.cpp/releases/tag/v0.9.9), the `windows-x64-cpu-portable` zip | unzip to `~/.memora/engine/audiocpp-v0.9.9-portable/` |
| [qwencleo-asr-q8_0.gguf](https://huggingface.co/mohammedaly22/QwenCleo-ASR-GGUF), 2.5 GB | `~/.memora/models/` |

Use the **portable** build. The plain `cpu` build crashes on processors without newer instructions.
To keep the files somewhere else, set `MEMORA_SPEECH_BINARY` and `MEMORA_SPEECH_MODEL` in `.env`.

On Linux, use the Linux build of the same release. This has not been tried yet.

## Run the backend

Three terminals, all in `backend/`:

```bash
uv run memora speech               # speech engine on 127.0.0.1:8090
uv run memora worker               # picks up uploads and transcribes them
uv run memora api                  # the API on http://127.0.0.1:8000
```

Check it: open <http://127.0.0.1:8000/docs>. `http://127.0.0.1:8000/health` should answer
`{"status":"ok"}`.

After changing backend code, restart the worker as well as the API. A worker left running keeps
using the old code.

## 3. Phone app

### Tools

| Tool | Version used | Notes |
| --- | --- | --- |
| [Flutter](https://docs.flutter.dev/get-started/install) | 3.50.4 | `git clone --depth 1 --branch 3.50.4 https://github.com/flutter/flutter.git` and add its `bin` to PATH |
| JDK | 17 or newer (23 was used) | set `JAVA_HOME` |
| [Android command-line tools](https://developer.android.com/studio#command-line-tools-only) | latest | unzip so that `sdkmanager` is at `<sdk>/cmdline-tools/latest/bin/` |

Then, once:

```bash
sdkmanager --sdk_root=<sdk> --licenses          # answer y to each
sdkmanager --sdk_root=<sdk> "platform-tools"    # gives you adb
flutter config --android-sdk <sdk>
```

The first build downloads the rest of what it needs by itself.

On Windows, if the project and your user folder are on different drives, the build fails with
"Could not close incremental caches". Add this line to `C:\Users\<you>\.gradle\gradle.properties`:

```
kotlin.incremental=false
```

On a computer with 8 GB of memory, also add `org.gradle.jvmargs=-Xmx2560m` there.

### Build

In `app/`:

```bash
flutter pub get
flutter test                                              # 12 tests should pass
flutter build apk --release --target-platform android-arm64
```

The app file is `app/build/app/outputs/flutter-apk/app-release.apk`.

The app is built to talk to `http://127.0.0.1:8000`. For a backend with a public address, add
`--dart-define=API_URL=https://your.address` to the build command.

### Put it on an Android phone

1. On the phone: Settings, About phone, tap the build number seven times, then turn on
   **USB debugging** in Developer options.
2. Connect the cable and allow the computer when the phone asks.
3. Install and link the phone to the backend on your computer:

```bash
adb install -r app/build/app/outputs/flutter-apk/app-release.apk
adb reverse tcp:8000 tcp:8000
```

`adb reverse` makes the computer's backend appear on the phone at `127.0.0.1:8000`. Run it again
every time the cable is reconnected.

Xiaomi and Redmi phones refuse `adb install` unless "Install via USB" is on. Instead, copy the file
and install it from the phone's Files app:

```bash
adb push app/build/app/outputs/flutter-apk/app-release.apk /sdcard/Download/memora.apk
```

### An iPhone, or any phone without a cable

`adb reverse` is Android only. Other phones need an https address for the API:

1. In `backend/.env`, set `MEMORA_DEV_LOGIN=false` and restart the API. The test sign-in has no
   password, so it must never be reachable from outside.
2. Run `cloudflared tunnel --url http://127.0.0.1:8000`. It prints an address.
3. In the app, on the sign-in page, tap the server icon at the top right and enter that address.

The address changes every time the tunnel restarts. The computer must stay on and online.

### First recording

Open MEMORA, agree to the terms, and create an account with an email and a password.
Tap **Record**, confirm everyone agreed, speak, stop, and give the recording a name. On a
laptop processor, the transcript takes about as long as the recording lasted.

## 4. Connect Claude

The assistant is what writes the summary, goals, tasks and decisions. See
[assistants.md](assistants.md) for what it can do.

### Claude Code, on the same computer

```bash
cd backend
uv run memora mcp-token you@example.com         # the email you used in the app; prints a token
claude mcp add --transport http --scope user memora http://127.0.0.1:8000/mcp \
  --header "Authorization: Bearer <the token>"
```

### claude.ai

claude.ai needs a public https address. This opens a free Cloudflare tunnel to the MCP server only;
the phone API is not reachable through it.

1. Download [cloudflared](https://github.com/cloudflare/cloudflared/releases) for Windows to
   `D:\tools\cloudflared\cloudflared.exe` (or change the path at the top of the script).
2. Run `powershell -File backend\scripts\tunnel.ps1`. It prints the connector address and restarts
   the API so the app shows the same address.
3. In claude.ai: Settings, Connectors, Add custom connector, paste the address.
4. When the "Connect MEMORA" page asks for a code, open the app: Settings,
   **Connect an assistant**. The code works once, for 10 minutes.

The tunnel's address changes every time it restarts, and the connector must then be added again.

Then ask Claude, for example: *Analyse my MEMORA recording "Sales call" and save it.*

## Troubleshooting

| What you see | What to do |
| --- | --- |
| App says it can't reach MEMORA | Is the API running? Run `adb reverse tcp:8000 tcp:8000` again. |
| A recording stays on "Waiting to start" | The worker or the speech engine is not running. |
| The speech engine exits at once | Not enough free memory. Close other programs; it needs about 4 GB free. |
| Docker fails to pull or start PostgreSQL | Usually also memory. Restart Docker Desktop and try again. |
| Audio is deleted although you chose to keep it | An old worker is still running. Stop every `memora worker` and start one again. |
| `curl` from Git Bash fails against the tunnel address | Use `curl.exe` or a browser; this is a Git Bash quirk. |
