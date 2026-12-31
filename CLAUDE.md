# MEMORA

`README.md` says what this is and how it is laid out. `docs/install.md` has the setup steps,
`docs/architecture.md` how it works, and `docs/project-log.md` what was built and measured, in order.
`docs/brief.md` is the original assignment.

- `backend/`: Python. Run commands from that folder.
- `app/`: the Flutter phone app.

## Rules from the user

- **No new cost of any kind**: no paid services, APIs, models, subscriptions or infrastructure.
  Never assume an API account exists or is free; ask.
- **Never invent benchmarks or performance numbers.** Label anything that was not verified.
- Users must never see each other's data. Read memories only inside `db.as_user(...)`.
- Audio is deleted after transcription, unless the person recording chose to keep it (decided by
  the user on 2026-12-31). Transcript text never goes into logs.
- Never print or share values from `.env`.
- Commit or push only when asked.
- For deep research, start the research subagents on Sonnet and write the result yourself.

## Checks

- In `backend/`: `uv run pytest` (needs the database, not the speech engine) and `uv run ruff check .`
- In `app/`: `flutter analyze` and `flutter test`
