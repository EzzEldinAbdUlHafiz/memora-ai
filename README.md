# MEMORA

Record a conversation on your phone, get a searchable transcript in mixed Egyptian Arabic and
English, and let your own AI assistant turn it into a summary, goals, tasks and decisions that
appear back in the app.

Everything runs on machines you control. The speech model runs locally, there are no paid services,
and the analysis is done by the assistant the user already has (for example Claude), which connects
through MEMORA's MCP server.

```
 phone app ──upload──▶ API ──job──▶ worker ──▶ speech engine (QwenCleo-ASR, local)
     ▲                  │              │
     │                  └─ PostgreSQL ─┘
     │                        ▲
     └── summary, goals, ─────┤
         tasks, decisions     │
                        MCP server ◀── Claude (reads transcripts, saves its analysis)
```

## What it does

| Area | What you get |
| --- | --- |
| Recording | Background recording on the phone, or upload of an audio file. Consent is confirmed every time. Recordings wait on the phone when offline. |
| Transcript | Timed transcript of mixed Arabic and English, with search over what was said. |
| Organising | A name for every recording, folders (for example one per company), Personal and Business workspaces, filter by date, search by name. |
| Analysis | A page per recording with summary, goals, decisions and tasks, each linked to the line that proves it. A task list across recordings. |
| Audio | Deleted after transcription, or kept and playable if the user chooses. |
| Assistants | An MCP server with sign-in, so Claude can find a recording by name, folder or date, read it and save its analysis. It can also write a digest of a week. |
| Teams | Invite teammates into a Business workspace with a one-time code. Personal is never shared. |
| Getting data out | Share a recording as a Markdown document, or have every new transcript and analysis sent to a webhook. |

## Layout

```
memora/
├── backend/            Python: API, worker, speech pipeline, MCP server
│   ├── src/memora/
│   │   ├── api/            one module per area: account, sessions, folders, tasks, search, team
│   │   ├── assistants/     MCP server and its OAuth sign-in
│   │   ├── speech/         audio decoding, cutting into pieces, the speech engine client
│   │   ├── migrations/     the database, as numbered SQL files
│   │   ├── auth.py  db.py  jobs.py  pipeline.py  storage.py  config.py
│   │   ├── export.py  webhooks.py
│   │   └── __main__.py     the `memora` command
│   ├── tests/              61 tests against a real PostgreSQL
│   └── scripts/            accuracy measurement, public tunnel
├── app/                Flutter phone app (Android and iOS)
│   ├── lib/
│   │   ├── api.dart        everything the app says to the backend
│   │   ├── queue.dart      recordings waiting to upload
│   │   ├── theme.dart      colours, type and shared widgets
│   │   └── screens/        one file per screen
│   └── test/
└── docs/
    ├── install.md          set it up from nothing
    ├── architecture.md     how the parts fit and why
    ├── api.md              the HTTP API
    ├── assistants.md       connecting Claude, and the MCP tools
    ├── measurements.md     accuracy, speed and memory, as measured
    ├── project-log.md      what was built and decided, in order
    ├── brief.md            the original assignment
    └── research/           the research behind the choices
```

## Quick start

Full steps, including the speech model and building the app, are in
[docs/install.md](docs/install.md). In short:

```bash
cd backend
uv sync
uv run memora init                 # creates .env with random passwords
docker compose up -d --wait        # PostgreSQL
uv run memora migrate
uv run memora speech               # terminal 1: speech engine
uv run memora worker               # terminal 2: transcribes uploads
uv run memora api                  # terminal 3: http://127.0.0.1:8000/docs
```

```bash
cd app
flutter pub get
flutter build apk --release --target-platform android-arm64
```

## State of the project

Working and tested: recording, upload, transcription, search, names, folders, filters, kept audio,
the MCP server with sign-in, analysis and digests shown in the app, team workspaces, Markdown
export and the webhook.

Not built yet:

- **Real sign-in.** The app uses a test sign-in (email, no password) that only works from the same
  computer. Google and Apple sign-in exist in the backend but need client IDs.
- **Questions in the app.** The app's Ask tab has nothing behind it; ask the assistant instead.
- **Who said what.** Transcripts do not separate speakers. A task gets an owner only when the
  transcript names the person.
- **PDF export.** Export is Markdown; a PDF needs a renderer that handles Arabic.
- **A permanent public address.** Claude on the web connects through a temporary tunnel.

Accuracy and speed, as measured, are in [docs/measurements.md](docs/measurements.md).
How MEMORA compares with similar products, and what to add next, is in
[docs/research/competitors.md](docs/research/competitors.md).

## Checks

```bash
cd backend && uv run pytest && uv run ruff check .
cd app && flutter analyze && flutter test
```
