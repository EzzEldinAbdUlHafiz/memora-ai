# Assistants (MCP)

MEMORA does not analyse recordings itself. The user's own assistant does, through MEMORA's MCP
server: it reads a transcript, works out the summary, goals, tasks and decisions, and saves them so
they appear in the app.

How to connect Claude is in [install.md](install.md#4-connect-claude).

## What to say to the assistant

- *Analyse my MEMORA recording "Sales call with Ahmed" and save it.*
- *In the folder Nations of Sky, analyse every recording from this week.*
- *What did we agree about pricing in my MEMORA recordings?*
- *Write my MEMORA digest for this week and save it.*

Recordings are found by the name the user gave them, so distinct names help.

## Tools

| Tool | Does | Arguments |
| --- | --- | --- |
| `list_folders` | The user's folders and how many recordings each holds. | `workspace` |
| `list_recordings` | Recordings with their IDs. With `name`, the closest names come first. | `name`, `folder`, `recorded_from`, `recorded_to`, `workspace`, `limit` |
| `search` | Passages that mention given words, in Arabic or English. | `query`, `folder`, `recorded_from`, `recorded_to`, `workspace`, `limit` |
| `fetch` | One recording's whole transcript, line by line with times. | `id` |
| `save_analysis` | Saves a summary, goals, tasks and decisions for one recording. | `id`, `summary`, `goals`, `tasks`, `decisions` |
| `overview` | For every recording in a span of days: summary, goals, decisions and tasks, without transcripts. With no dates, the last 7 days. | `folder`, `recorded_from`, `recorded_to`, `workspace` |
| `save_digest` | Saves a digest the assistant wrote about a span of days, shown at the top of the app's list. | `period_start`, `period_end`, `text`, `workspace` |

Dates are written as `2026-12-31`. `workspace` is `personal` or `business`. Each goal, task and
decision can carry `at`, the time of the transcript line that proves it (for example `01:05`); the
app then links the item to that line. A task can also carry `assignee` and `due`.

## Owners of tasks

Transcripts do not say who is speaking. The assistant is told to give a task an owner only when
the transcript itself names the person: they are addressed by name, name themselves, or are named
as the one who will do it. Otherwise the owner is left empty rather than guessed. Saying names when
handing out work ("Sara, you take the proposal") is what makes owners appear.

## A weekly digest

MEMORA cannot start the assistant by itself. Either ask for a digest when you want one, or set up
a scheduled task in your assistant with a prompt such as *Write my MEMORA digest for the last 7
days and save it*. The digest covers what the recordings' analyses already say, so analyse the
week's recordings first; `overview` lists the ones that are not analysed yet.

## What the assistant can and cannot do

- It reads transcripts in every workspace the user is in: their Personal and Business ones, and
  any team they joined. Nothing else.
- The only things it can write are an analysis and a digest. It cannot rename, move or delete a
  recording, and it cannot reach the audio.
- A digest is saved to the user's own workspace, not to a team they joined.
- Saving an analysis replaces the earlier one for that recording, including which tasks were ticked.
- Transcripts are machine-made. A misheard name in the transcript will appear in the analysis.

## Sign-in

| Assistant | How it signs in | Lasts |
| --- | --- | --- |
| Claude Code on the same computer | A token from `uv run memora mcp-token <email>`, sent as a header. Test accounts only. | 30 days |
| claude.ai and other assistants on the internet | OAuth: the user types a one-time code from the app (Settings, Connect an assistant) on a page MEMORA serves. | 30 days, then connect again |

## The protocol

The server speaks MCP's Streamable HTTP transport at `POST /mcp`, written directly in
`backend/src/memora/assistants/mcp.py`: each request is one JSON-RPC message and gets one JSON
reply. There are no sessions and nothing is pushed to the client. Without a valid token it answers
401 and points the assistant at the sign-in.
