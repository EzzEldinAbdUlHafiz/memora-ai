# Project log

The working record of this project, oldest first: what was asked, built and measured, in the order
it happened. It began as a handover note between two laptops. Paths in it are relative to
`backend/` unless they start with a drive letter, and older sections name folders
(`D:\memora-backend`, `D:\memora-ai`) that were later merged into this one project.
For the current picture read `../README.md` and `architecture.md` first.

Written 30 December 2026, for whoever continues this work on another computer.

## The project in short

MEMORA is a TwinMind-like app for a 48-hour hackathon: record meetings with consent on iOS and
Android, transcribe mixed Egyptian Arabic and English, then offer summaries, tasks, search and chat,
plus a read-only MCP server so Claude can search a user's memories. Personal and Business
workspaces. It must add **no cost at all**. Full assignment: `docs/brief.md`.

What the user asked for, in order:

1. Research and a 48-hour plan. **Done.**
2. The plan as a readable PDF, and a short summary. **Done.**
3. "Start build the backend and transcription layer here with QwenCleo-ASR." **Built; the model is
   not measured yet.**
4. Move everything to another laptop with the full context. **This package.**

## Next steps

1. Set up this computer (below) and run the tests.
2. **Measure QwenCleo on the 40 real clips** in `samples/arzen`:
   `uv run python scripts/evaluate.py samples/arzen`. Results are saved after every clip, so it can
   be stopped and continued.
3. **Run one real recording through the whole system** (API, worker and engine together):
   `samples/conversation.aac`, 231 seconds. Check the transcript, the search, and that the audio is
   gone afterwards. If time is short, use `tests/data/conversation.aac`, 37 seconds.
4. Report the measured numbers to the user. If the transcripts are poor, the plan's next candidates
   are Jais-ASR (needs about 12 GB of GPU memory) and Cohere Transcribe 2.0 (runs without a GPU).
5. Then ask the user before building more. Suggested order: summaries, tasks and decisions; the MCP
   server; chat with quotes; the phone app.

## State

| Part | State |
| --- | --- |
| Sign-in, workspaces, uploads, job queue, search, audio and account deletion | Built. 45 automated tests, with a stand-in for the speech model |
| QwenCleo through audio.cpp | Works on CPU (first laptop) and on an NVIDIA card (second laptop) |
| Accuracy on 40 clips | **Measured 30 Dec 2026: 46.2% word errors** (148 of 320 words), 5 of 40 clips with no errors. See "Measured on the second laptop" |
| Whole system with the real model | **Run once**: `samples/conversation.aac` went from upload to transcript to search, and the audio was deleted |
| Google and Apple sign-in | Built and tested with fake keys; needs real client IDs |
| NVIDIA card | **Works** with the `cuda12.4` build plus the `cudart` DLLs copied beside `audiocpp_server.exe` (RTX 3050 4 GB, driver 552.27). The model takes about 2.8 GB of the card's memory |
| Summaries, tasks, decisions, chat, suggestions, embeddings, MCP server, phone app | **Not started** |

The only real measurement so far, on an i5-8250U with 8 GB of memory, already short of memory:
one 6.7 s clip took 11.9 s to transcribe (28.9 s including loading the model).

- Said: و تعليمي كان مدارس language لحد تالتة إعدادي
- Heard: وتعليمي كان مدارس language في الأول لحد طلعت عادي

One clip says nothing reliable about accuracy. The model's author reports about 21% word errors on
mixed speech, against 59% for Whisper large-v3, but nobody else has confirmed it and the author's
results table contains an error.

## Measured on the second laptop

30 December 2026. i5-1240P, 8 GB of memory, RTX 3050 Laptop with 4 GB, engine in `cuda` mode.

- **Accuracy, 40 ArzEn clips (154 s, one speaker):** 46.2% word errors with `scripts/evaluate.py`.
  That is far from the author's 21%. Part of it is scoring: the references write "و" as a separate
  word and the model attaches it. Ignoring that, 40.5% (122 of 301). Words like "اوكي" for "Okay"
  and "3" for "تلت" also count as errors. The rest are real mishearings.
- **English words:** 36 came out in Latin letters where 52 were said; some are written in Arabic
  letters instead ("الفاكليتي", "الميجر"), so a search for "major" finds nothing.
- **Speed:** 39 clips took 19.4 s for 151.5 s of audio, 7.8 times faster than real time. The first
  request also loads the model: 14.8 s.
- **Whole system:** `samples/conversation.aac` (230.8 s) was ready 19.4 s after the upload finished,
  in 14 pieces, the longest 28.0 s. Search found "software", "القاهرة", "القاهره", "تاريخ مصر" and
  "fundraising". The audio folder was empty afterwards.
- **CPU only, same laptop** (`cpu-portable` build, no graphics card used, 4 threads): 45.6% word
  errors, so the same accuracy. 39 clips took 129.6 s for 151.5 s of audio: 1.2 times faster than
  real time. Model load 13.7 s. The engine used 2.9 GB of memory, 3.4 GB at its peak. 8 threads
  gave the same speed (126.8 s). Docker had to be closed to make room in 8 GB.
- Results are kept in `samples/arzen/heard-cuda.json`, `heard-cpu-4threads.json` and `heard.json`
  (CPU, 8 threads).
- Search answers with passages of several pieces, so a hit's start time can be minutes before the
  words that matched.
- On this laptop `docker compose` is not installed as a plugin; `docker-compose` works.

## Other models compared, CPU only

30 December 2026, same laptop, 4 threads, no graphics card. Two test sets:

- **ArzEn, 40 clips, 154 s:** spontaneous interview speech (`samples/arzen`).
- **Perle, 60 clips, 385 s:** every fifth Egyptian clip of
  [Perle-ai/ASR_Code_Switch](https://huggingface.co/datasets/Perle-ai/ASR_Code_Switch) (MIT), in
  `samples/perle`. Clear, read sentences full of work words ("deploy", "meeting", "feature").
  Not spontaneous speech.

| Model | ArzEn word errors | Perle word errors | English words in Latin letters (Perle, of 261) | Speed | Peak memory |
| --- | --- | --- | --- | --- | --- |
| QwenCleo-ASR q8 | 45.6% | **14.3%** | 226 | 1.1 to 1.2x real time | 3.1 to 3.4 GB |
| Cohere Transcribe 2.0 q8, language automatic | **34.4%** | 20.0% | 167 | 2.2 to 2.3x | 3.4 to 3.5 GB |
| Cohere Transcribe 2.0 nano q8, automatic | 48.8% | 31.8% | 85 | 7.3 to 7.7x | 1.2 GB |
| Whisper small, Egyptian code-switching fine-tune | not valid (see below) | 33.4% | 204 | 1.1 to 1.7x | 0.65 GB |
| Whisper large-v3-turbo, Egyptian code-switching fine-tune | not run | 27.5% on 31 clips | 121 of 141 | 0.32x: slower than real time | not recorded |
| Nemotron 3.5 ASR 0.6B q8 | 70.9% | not run | 17 of 52 on ArzEn | 7.1x | 1.8 GB |

- **The Whisper fine-tunes were trained on ArzEn**, so their ArzEn score means nothing: the small
  one got 2.2% there and 33.4% on clips it had not seen. Whether QwenCleo or Cohere saw the Perle
  sentences in training is unknown.
- Fixing Cohere nano to Arabic made it worse (50.0% on ArzEn, 18 Latin words of 52).
- Cohere and Nemotron run in the audio.cpp engine already installed (families `cohere_asr2`,
  `nemotron_asr`; files from `audio-cpp/audio.cpp-gguf`). The Whisper models need whisper.cpp
  (`~/.memora/engine/whispercpp-b5907`). All model files are in `~/.memora/models`.
- Per-clip results: `samples/*/heard-<model>.json`.
- Not tried: Jais-ASR (needs a 12 GB graphics card), Voxtral Arabic (no build under 4 GB found).

## Set up this computer

First ask the user for, or look up, its processor, memory and graphics card.

1. Install [uv](https://docs.astral.sh/uv/) and Docker, and start Docker.
2. In this folder:

   ```bash
   uv sync
   uv run memora init
   docker compose up -d --wait
   uv run memora migrate
   uv run pytest
   ```

   `memora init` makes new passwords. The old `.env` was left out on purpose and is not needed.
3. Download the model, 2.5 GB. `-C -` continues a broken download, so repeat it until it finishes.
   In PowerShell, write `curl.exe`.

   ```bash
   mkdir -p ~/.memora/models ~/.memora/engine
   curl -L -C - -o ~/.memora/models/qwencleo-asr-q8_0.gguf https://huggingface.co/mohammedaly22/QwenCleo-ASR-GGUF/resolve/main/qwencleo-asr-q8_0.gguf
   ```

   Size 2,477,476,256 bytes, SHA-256
   `8836043dcd4d1fd0df9c253920bbbca1c0c3d6def80adb88bf31b2bf71639039`. It can also be copied by USB
   from `C:\Users\hp\.memora\models\` on the first laptop.
4. Download the speech engine from the
   [audio.cpp v0.9.9 release](https://github.com/0xShug0/audio.cpp/releases/tag/v0.9.9):

   | Computer | File |
   | --- | --- |
   | Windows, no NVIDIA card | `audio-v0.9.9-bin-windows-x64-cpu-portable.zip` (the one that was used) |
   | Windows, NVIDIA card | `audio-v0.9.9-bin-windows-x64-cuda13.3.zip` or `cuda12.4`; the matching `cudart` zip appears to hold the CUDA files it needs |
   | Mac, Apple chip | `audio-v0.9.9-bin-macos-arm64-metal.tar.gz` |
   | Linux | `audio-v0.9.9-bin-ubuntu-x64-cpu-portable.tar.gz` |

   On Windows without NVIDIA, unzip it to `~/.memora/engine/audiocpp-v0.9.9-portable/`, so that
   `audiocpp_server.exe` is directly inside. Anywhere else, set `MEMORA_SPEECH_BINARY` in `.env` to
   the full path of the server program. For NVIDIA also set `MEMORA_SPEECH_BACKEND=cuda`. Only the
   first row has been tried; for a Mac, check the engine's own docs for the backend name.
5. Start `uv run memora speech`, `uv run memora worker` and `uv run memora api` in three terminals.

## Decisions already made

Reasons and sources are in `docs/plan.pdf` and `docs/research/`. Don't redo this research unless
something turns out to be wrong.

- **QwenCleo-ASR** for speech, always told that the language is Arabic. English words still come out
  in Latin letters; the quantized model misdetects languages when left to guess.
- **audio.cpp** serves the model, so no PyTorch or GPU is required.
- **Recordings are cut at pauses into pieces of at most 28 s.** The piece times are the timestamps;
  there are no word times and no speaker names.
- **FastAPI and one PostgreSQL**, which also holds the job queue (Procrastinate). No Redis.
- **PostgreSQL keeps users apart** with forced row-level security, not only the API code.
- **No fork.** Speakr is the closest app, but it has no native iOS app and its AGPL license would
  make the changes public.
- **Phone app:** Capacitor 8 with `@capgo/capacitor-audio-recorder` 8.4.x recording AAC, tested on
  real locked phones in the first hours; Expo is the fallback. See `docs/research/mobile_stack.md`.
- **MCP server:** four read-only tools named `search`, `summary_search`, `todo_search` and `fetch`.
  Access tokens first, OAuth after. The token table already has a `kind` of `app` or `mcp`.
- **Summaries and chat:** Gemma 4 on the user's own machine; every chat answer must show a quote.
- **Don't send recordings to Gemini's free tier.** Google may use and review that content.

Left simple on purpose: audio is always deleted (no "keep audio" choice), search is by words and
similar spelling only, there is no sign-in rate limit, and workspaces cannot be shared yet. When
sharing is added, `storage.py` must find audio by `sessions.created_by`.

## Problems already solved

- The plain Windows CPU build of audio.cpp crashes with `0xc000001d` on older processors. Use the
  portable build.
- The model needs about 2.5 GB of memory by itself. Have 4 GB free before starting the engine.
- `/v1/auth/logout` must stay above `/v1/auth/{provider}` in `api.py`.
- psycopg needs the selector event loop on Windows; `jobs.py` already handles it.

## Questions the user has not answered yet

1. Which machine will run the models: processor, memory, NVIDIA card?
2. Apple Developer account, Google Play account, and a Mac? Without them, zero cost is impossible
   for the app stores: Apple is $99 a year and Google Play $25 once.
3. Are the company's Groq, Gemini and Anthropic accounts free or paid?
4. Who collects 20–30 consented clips of real mixed speech, with typed transcripts?
5. Who asks a lawyer about Egypt's data protection law? Until then, use only the team's recordings.
6. Google and Apple OAuth client IDs for real sign-in.

## What is in this package

| Path | What |
| --- | --- |
| `src/`, `tests/`, `scripts/` | The backend |
| `docs/plan.pdf` | The 18-section research report and 48-hour plan (31 pages) |
| `docs/research/` | Research notes with sources, and the first database design with its isolation test |
| `samples/` | 40 real clips with transcripts and one stitched conversation, from the [ArzEn corpus](https://huggingface.co/datasets/marioraafat10/arzen-clean), CC BY-SA 4.0. Ignored by git |

**Still only on the first laptop:** the model and engine (download links above).

## Added on the second laptop: phone app and MCP server

- **Phone app:** `D:\memora-ai` is a clone of github.com/EzzEldinAbdUlHafiz/memora-ai. Its Flutter app
  (`mobile/`) was rewired, uncommitted, to this backend: `lib/api.dart` translates the screens'
  requests into this API (test sign-in by email, PUT session, PUT audio part, complete). Summaries,
  tasks, Ask and assistant connections are not in this backend, so those screens stay empty.
  Built with Flutter 3.50.4 in `D:\tools\flutter`, Android SDK in `D:\tools\android-sdk`, JDK 23.
  The phone reaches the API over USB with `adb reverse tcp:8000 tcp:8000`.
  Measured once: a 63 s recording from the phone was transcribed in 82 s on CPU.
- **MCP server:** `src/memora/mcp.py`, served by the API at `POST /mcp` (Streamable HTTP, written
  directly, no SDK). Read-only tools: `list_recordings`, `search`, `fetch`. It stores no summaries or
  tasks; the assistant works them out from the fetched transcript. Opened only by a token of kind
  `mcp` (`uv run memora mcp-token EMAIL`, test sign-in accounts only, valid `session_days`).
  Tests in `tests/test_mcp.py`. Connected to Claude Code on this laptop (user scope, name `memora`).
  Not done: OAuth and a public address, which claude.ai and the Claude phone app need.

### Later the same day: analysis back to the app, and claude.ai

- **Analysis storage:** migration `002_analysis.sql` adds `sessions.summary`, `tasks`, `decisions`
  (row-level security like the rest). MCP tool `save_analysis` writes them; it is the only thing the
  MCP server can write. The API returns them on `GET /v1/sessions/{id}`, plus `GET /v1/tasks` and
  `PATCH /v1/tasks/{id}`. The app shows them (its `lib/api.dart` maps the shapes).
- **claude.ai sign-in:** `src/memora/oauth.py` is a minimal OAuth 2.1 (self-registration, PKCE,
  no refresh tokens, pending sign-ins in memory). The user proves who they are with a one-time code
  from the app (`POST /v1/assistant-code`, Settings > Connect an assistant). Callback pages are
  limited to claude.ai, claude.com and localhost.
- **Public address:** `uv run memora mcp-public` serves only `/mcp` and the sign-in on port 8001;
  `scripts\tunnel.ps1` puts a free Cloudflare quick tunnel in front of it and restarts the API with
  `MEMORA_PUBLIC_URL`. The address changes on every run. cloudflared is in `D:\tools\cloudflared`.
- Checked through the tunnel: sign-in page 200, other sites 400, wrong code 401, phone API 404.
  **Not checked:** an actual connection from claude.ai (needs the user in their browser).
- Git Bash `curl` fails against the tunnel address with error 43; use Python or `curl.exe`.

### Names, goals, folders and the new app design

- The app repo was pulled to `aea6ddc` (redesign). The adaptation to this backend was re-applied on
  top, still uncommitted; a copy of the earlier patch is not kept in the repo.
- **Names:** the app asks for a name after each recording and can rename one. `save_analysis` no
  longer renames. MCP `list_recordings` takes `name`.
- **Goals:** migration `003_goals.sql` adds `decisions.kind` (`decision` or `goal`); `save_analysis`
  takes `goals`; the session page shows Goals, Decided, To do.
- **Folders and filters:** migration `004_folders.sql` adds `folders` and `sessions.folder_id`
  (a folder must be in the recording's own workspace). API: `/v1/folders` (list, create, rename,
  delete), `PATCH /v1/sessions/{id}` takes `title` and/or `folder_id`, `GET /v1/sessions` takes
  `folder_id`, `recorded_from`, `recorded_to`, `name`. MCP: `list_folders`, and `folder`,
  `recorded_from`, `recorded_to` on `list_recordings` and `search`.
- The app's Ask tab and follow-up suggestions still have nothing behind them on this backend.

### Keeping the audio

- The user decided on 2026-12-31 that recordings can be kept. Migration `005_keep_audio.sql` adds
  `sessions.keep_audio`; the app sends it (its switch is on by default). Kept audio stays in the
  session's folder as `kept`, is skipped by the cleanup job, and is served with seeking by
  `GET /v1/sessions/{id}/audio`; `DELETE` on the same path removes it and keeps the transcript.
- The app plays it with the `audioplayers` package after fetching it to a temporary file.
- The worker must be restarted after pipeline changes; an old worker deletes audio regardless.

### One project folder

On 31 December 2026 the backend (`D:\memora-backend`) and the adapted app (`D:\memora-ai\mobile`)
were copied into one project, `D:\memora`, with `backend/`, `app/` and `docs/`. The large `api.py`
was split into `api/` (one module per area) and the MCP server and its sign-in moved to
`assistants/`. All 56 backend tests and 11 app tests pass in the new place. This file was
`HANDOFF.md` before. Competitor research was added as `docs/research/competitors.md`.

### Owners, export, webhook, sharing, digest

Added on 31 December 2026, all in `D:\memora`. 61 backend tests and 12 app tests pass.

- **Owners:** the MCP instructions tell the assistant to name a task's owner only when the
  transcript names the person, and never to guess.
- **Export:** `GET /v1/sessions/{id}/export` gives Markdown; the app shares it as a file with the
  `share_plus` package. PDF was not built.
- **Webhook:** one per workspace (`webhooks` table), delivered by a job with three tries, signed
  with HMAC, public https addresses only. Tested with a stand-in receiver; never sent to a real
  address.
- **Sharing:** migration `006_sharing.sql`. One-time invite codes, membership through database
  functions, audio filed under the person who recorded so teammates reach the same file. Deleting a
  recording is limited to its recorder and the workspace owner.
- **Digest:** MCP tools `overview` and `save_digest`, table `digests`, shown at the top of the
  app's list. The assistant has to be asked or scheduled on its own side.
- Not tried on a phone yet: the team, webhook and digest screens, sharing a file, and the audio
  player.
