# HTTP API

What the phone app uses. The live, always-current description is at
<http://127.0.0.1:8000/docs> while the API runs.

Every route except sign-in and `/health` needs `Authorization: Bearer <token>`. Errors come back as
`{"detail": "a_short_code"}`.

## Account

| Route | Does |
| --- | --- |
| `POST /v1/auth/register` | Makes an account from `email` and `password` (at least 10 characters). Returns `access_token`. `email_taken` if it exists. |
| `POST /v1/auth/login` | Signs in with `email` and `password`. Returns `access_token`. After 10 wrong tries in 15 minutes: `too_many_attempts`. |
| `POST /v1/auth/google`, `/v1/auth/apple` | Sign in with the provider's ID token. Returns `access_token`. Needs client IDs in `.env`. |
| `POST /v1/auth/dev` | Test sign-in with an email alone. Only exists when `MEMORA_DEV_LOGIN=true`, the API refuses to start that way on a public address, and requests that came through a tunnel are refused. |
| `POST /v1/auth/logout` | Ends this token. |
| `GET /v1/me` | The user and their Personal and Business workspace IDs. |
| `DELETE /v1/me` | Deletes the account and everything in it. |
| `POST /v1/assistant-code` | A one-time code, and the public address if one is set, for linking an assistant. |

## Recordings

| Route | Does |
| --- | --- |
| `PUT /v1/sessions/{id}` | Creates a recording. The phone chooses the ID. Needs `consent_confirmed: true`; takes `title` and `keep_audio`. Safe to repeat. |
| `PUT /v1/sessions/{id}/audio/{part}` | One part of the audio as raw bytes, numbered from 1, at most 95 MB. Repeating a part replaces it. |
| `POST /v1/sessions/{id}/audio/complete` | All parts are sent; queues the transcription. |
| `GET /v1/sessions` | Lists a workspace's recordings, newest first. Filters: `folder_id`, `recorded_from`, `recorded_to`, `name`. Pages with `before` and `limit`. |
| `GET /v1/sessions/{id}` | One recording with its transcript, summary, goals, decisions and tasks. `transcribed_ms / duration_ms` is the progress while it is transcribing. |
| `PATCH /v1/sessions/{id}` | Renames it (`title`) or moves it (`folder_id`, or `null` to take it out). |
| `POST /v1/sessions/{id}/retry` | Tries a failed transcription again. If it answers `uploading`, the audio is gone and must be sent again. |
| `DELETE /v1/sessions/{id}` | Deletes the recording, its transcript, analysis and audio. |
| `GET /v1/sessions/{id}/audio` | The kept audio, with seeking. 404 if it was not kept. |
| `DELETE /v1/sessions/{id}/audio` | Deletes kept audio and keeps the transcript. |

A recording's `status` is one of `uploading`, `queued`, `transcribing`, `ready`, `failed`.

## Folders

| Route | Does |
| --- | --- |
| `GET /v1/folders?workspace_id=` | Folders with how many recordings each holds. |
| `POST /v1/folders` | Creates one. 409 if the name is taken in that workspace. |
| `PATCH /v1/folders/{id}` | Renames it. |
| `DELETE /v1/folders/{id}` | Deletes the folder. Its recordings are kept, without a folder. |

## Teams

Only a Business workspace can be shared, and only its owner can invite.

| Route | Does |
| --- | --- |
| `POST /v1/workspaces/{id}/invite` | A one-time code for one teammate, valid 48 hours. |
| `POST /v1/workspaces/join` | Joins the workspace the `code` belongs to. |
| `GET /v1/workspaces/{id}/members` | Who is in it. |
| `DELETE /v1/workspaces/{id}/members/{user}` | The owner removes a teammate, or a teammate leaves. What they recorded stays. |

`GET /v1/me` lists every workspace the person is in, their own first, with `role`, `owner_email`
and `members`. Teammates can read, add and analyse everything in the workspace. Only the person who
recorded something, or the owner, can delete it.

## Export, webhook and digests

| Route | Does |
| --- | --- |
| `GET /v1/sessions/{id}/export` | The recording as Markdown: summary, goals, decisions, tasks, transcript. |
| `PUT /v1/workspaces/{id}/webhook` | Sets the address (`url`). Returns the signing `secret`, this once. |
| `GET`, `DELETE /v1/workspaces/{id}/webhook` | Shows it with the result of the last delivery, or removes it. |
| `GET /v1/digests?workspace_id=` | Digests the assistant wrote, newest first. |

### What the webhook receives

A `POST` when a transcript is ready (`transcript.ready`) and when an analysis is saved
(`analysis.saved`). Failed deliveries are tried three times.

```json
{
  "event": "analysis.saved",
  "recording": {
    "id": "…", "name": "Weekly sync", "folder": "Nations of Sky", "workspace": "business",
    "recorded_at": "2026-12-30T10:00:00+00:00", "minutes": 1.2, "status": "ready",
    "summary": "…",
    "goals": [{"text": "…", "at": "01:05"}],
    "decisions": [{"text": "…", "at": null}],
    "tasks": [{"text": "…", "assignee": "Ahmed", "due": "Thursday", "done": false, "at": "01:05"}],
    "transcript": [{"at": "01:05", "speaker": null, "text": "…"}]
  },
  "markdown": "# Weekly sync\n…"
}
```

Headers: `X-Memora-Event`, and `X-Memora-Signature: sha256=<hex>`, the HMAC-SHA256 of the exact
body with the secret. Check it before trusting a delivery.

The address must be `https` and resolve to public internet addresses. This is checked when it is
set and again before each delivery, and redirects are not followed, so the server cannot be made to
call machines on its own network.

## Tasks and search

| Route | Does |
| --- | --- |
| `GET /v1/tasks?workspace_id=` | Tasks across recordings, newest recording first. Optional `folder_id`. |
| `PATCH /v1/tasks/{id}` | Ticks or unticks a task (`done`). |
| `GET /v1/search?workspace_id=&q=` | Passages that mention the words, best match first. |

## Limits

| Limit | Value | Setting |
| --- | --- | --- |
| One upload part | 95 MB | `MEMORA_MAX_PART_MB` |
| One recording, all parts | 500 MB | `MEMORA_MAX_AUDIO_MB` |
| Length transcribed | 4 hours | `MEMORA_MAX_AUDIO_HOURS` |
| Unfinished audio is removed after | 24 hours | `MEMORA_AUDIO_MAX_AGE_HOURS` |
| Tokens last | 30 days | `MEMORA_SESSION_DAYS` |
