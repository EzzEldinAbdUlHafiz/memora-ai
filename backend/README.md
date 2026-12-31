# MEMORA backend

The API, the transcription worker, the speech pipeline and the MCP server. Python, managed with
[uv](https://docs.astral.sh/uv/). Setup is in [../docs/install.md](../docs/install.md).

## Commands

Run from this folder.

| Command | Does |
| --- | --- |
| `uv run memora init` | Creates `.env` with random passwords. Once. |
| `uv run memora migrate` | Creates or updates the database. |
| `uv run memora speech` | Runs the speech engine. |
| `uv run memora worker` | Transcribes uploads. |
| `uv run memora api` | Runs the API on `127.0.0.1:8000`. |
| `uv run memora mcp-public` | Runs only the MCP server and its sign-in on `127.0.0.1:8001`, to put behind a tunnel. |
| `uv run memora mcp-token <email>` | Prints an assistant token for a test account. |
| `uv run pytest` | The tests. Needs the database, not the speech engine. |
| `uv run ruff check .` | The linter. |

## Layout

```
src/memora/
├── __main__.py        the `memora` command
├── config.py          settings, read from .env (all start with MEMORA_)
├── db.py              database access; memories only inside as_user(...)
├── auth.py            sign-in and tokens
├── storage.py         audio files on disk
├── jobs.py            the job queue and scheduled clean-up
├── pipeline.py        upload to transcript
├── export.py          a recording as data or as a Markdown document
├── webhooks.py        delivery to the address a workspace chose
├── api/               the phone's HTTP API
│   ├── schemas.py         what is sent and received
│   ├── account.py         sign-in, the signed-in person, assistant link code
│   ├── sessions.py        recordings and their audio
│   ├── folders.py
│   ├── tasks.py
│   ├── search.py
│   └── team.py            sharing a workspace, its webhook, its digests
├── assistants/        what Claude connects to
│   ├── mcp.py             the MCP tools
│   └── oauth.py           sign-in for assistants on the internet
├── speech/            audio decoding, cutting at pauses, the engine client
└── migrations/        numbered SQL files, applied in order
tests/                 against a real PostgreSQL, with a scripted speech engine
scripts/
├── evaluate.py        measures accuracy on a folder of clips
└── tunnel.ps1         opens a public address for the MCP server
```

## Adding to it

- **A database change:** add the next numbered file in `migrations/`. Tables that hold memories
  must enable and force row-level security like the existing ones.
- **A route:** put it in the matching module in `api/`, with its shapes in `schemas.py`.
- **An assistant tool:** add the function and its entry in `TOOLS` in `assistants/mcp.py`.
- Restart the worker as well as the API after a change.

## Measuring accuracy

With the speech engine running, put clips and a `refs.json` in a folder:

```bash
uv run python scripts/evaluate.py samples/my-clips
```

Results so far are in [../docs/measurements.md](../docs/measurements.md).

## Before real users

- Set `MEMORA_DEV_LOGIN=false`. People sign in with an email and password; Google and Apple also
  need client IDs.
- Put the API behind HTTPS. Password tries are limited per email and per client, in memory.
- Keep the audio folder and the database on an encrypted disk, and back the database up.
