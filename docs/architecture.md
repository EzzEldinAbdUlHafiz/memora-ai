# Architecture

## The parts

| Part | What it is | Where |
| --- | --- | --- |
| Phone app | Flutter. Records, uploads, shows transcripts and analysis. | `app/` |
| API | FastAPI. Everything the phone asks for. | `backend/src/memora/api/` |
| Worker | A job queue inside PostgreSQL (Procrastinate). Transcribes uploads. | `jobs.py`, `pipeline.py` |
| Speech engine | [audio.cpp](https://github.com/0xShug0/audio.cpp) running the QwenCleo-ASR model, as a separate local process. | started by `memora speech` |
| Database | One PostgreSQL. Holds accounts, transcripts, analysis and the job queue. | `migrations/` |
| MCP server | Lets an assistant read transcripts and save its analysis. | `assistants/` |

There is deliberately no language model on the server. The summary, goals, tasks and decisions are
written by the assistant the user already has, through the MCP server. That keeps the server small
and free to run.

## A recording, start to finish

1. **Record.** The phone records to a file of its own (AAC, 16 kHz, one channel, about 29 MB an
   hour). The user confirms consent first and names the recording afterwards.
2. **Upload.** The app picks the recording's ID itself, so it can repeat any step after a lost
   connection without creating a second copy. It creates the session, sends the audio in parts, and
   says when all parts are there. Until then the file stays on the phone.
3. **Queue.** Completing the upload adds a job in the same database transaction that changes the
   status, so a recording can never be "queued" without a job.
4. **Transcribe.** The worker decodes the audio, cuts it at pauses into pieces of at most 30
   seconds (Silero voice detection), and sends one piece at a time to the speech engine. Each piece
   is saved as it finishes, so a crash resumes where it stopped.
5. **Index.** Neighbouring pieces are joined into passages for search.
6. **Audio.** The audio is deleted, unless the user chose to keep it. Unfinished uploads are
   removed after 24 hours.
7. **Analyse.** The user asks their assistant. It finds the recording by name, folder or date,
   reads the transcript, and calls `save_analysis`. The app shows the result on the recording's
   page.

## Data

| Table | Holds |
| --- | --- |
| `users`, `workspaces`, `workspace_members` | Accounts. Each user gets a Personal and a Business workspace. |
| `api_tokens` | Hashes of sign-in tokens, of kind `app` (phone) or `mcp` (assistant). |
| `folders` | Named groups of recordings inside one workspace. |
| `sessions` | One row per recording: name, time, status, summary, folder, whether audio is kept. |
| `segments` | The transcript, one row per piece, with start and end times. |
| `chunks` | Search passages built from segments. |
| `tasks`, `decisions` | What the assistant found. `decisions.kind` is `decision` or `goal`. Each can point at the transcript line that proves it. |
| `digests` | Text the assistant wrote about a span of days. |
| `workspace_invites` | Hashes of one-time codes for joining a Business workspace. |
| `webhooks` | One address per workspace that is told about new transcripts and analyses. |

Kept audio is a file on disk, at `<audio dir>/<user who recorded>/<session>/kept`.

## Keeping people's data apart

- **The database enforces it, not only the API.** Every table that holds memories has forced
  row-level security: a query sees nothing unless the transaction names a user who belongs to that
  workspace. Application code reads memories only inside `db.as_user(...)`.
- **A folder must be in the recording's own workspace**; the database refuses anything else.
- **Membership changes only through database functions.** Nobody can read or write another
  person's membership rows; inviting, joining, listing and removing each go through a function that
  checks who is asking. A Personal workspace can never have a second member.
- **The webhook only calls public https addresses**, checked when set and before each delivery.
- **Tokens are stored as hashes** and expire after 30 days.
- **An assistant's token is a separate kind.** It opens the MCP server and nothing else, and the
  only thing the MCP server can write is an analysis.
- **Transcript text never goes into logs.**

## Search

Each passage is indexed three ways (English, Arabic and plain words) after Arabic spelling variants
are unified, and also by letter groups for fuzzy matching. So `القاهره` finds `القاهرة`, and an
English word glued to an Arabic prefix is still found. Search is by words, not by meaning: a word
written in Arabic letters is not found by its English spelling.

## The assistant's sign-in

Claude Code on the same computer uses a token directly. Assistants on the internet use a minimal
OAuth 2.1 flow (`assistants/oauth.py`): the assistant registers itself, sends the user to a page
served by MEMORA, and the user proves who they are by typing a one-time code shown in the app.
Only Claude's own callback pages and programs on the user's computer are accepted as destinations.

`memora mcp-public` serves only the MCP server and this sign-in, so that is all a tunnel or a
reverse proxy can reach.

## Choices and why

| Choice | Why |
| --- | --- |
| QwenCleo-ASR, local | Best measured on clear mixed Arabic and English speech among models that fit in 4 GB. See [measurements.md](measurements.md). |
| No server-side language model | No cost and little memory; the user's own assistant does that work. |
| One PostgreSQL for data and the job queue | One thing to run and back up; jobs and status change together. |
| The phone chooses recording IDs | Uploads can be retried safely when the connection drops. |
| The MCP protocol written directly | It is a few JSON messages; no extra dependency. |
