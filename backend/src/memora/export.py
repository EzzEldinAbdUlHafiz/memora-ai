"""One recording as plain data or as a Markdown document, for export and webhooks."""

from uuid import UUID

from psycopg import Connection


def _clock(ms: int) -> str:
    return f"{ms // 60000:02d}:{ms // 1000 % 60:02d}"


def recording(conn: Connection, session_id: UUID, transcript: bool = True) -> dict | None:
    """Everything known about a recording, or None if this user cannot see it."""
    session = conn.execute(
        "SELECT s.id, s.title, s.started_at, s.duration_ms, s.status, s.summary, w.kind AS workspace,"
        " f.name AS folder FROM sessions s JOIN workspaces w ON w.id = s.workspace_id"
        " LEFT JOIN folders f ON f.id = s.folder_id WHERE s.id = %s",
        [session_id],
    ).fetchone()
    if session is None:
        return None
    noted = conn.execute(
        "SELECT kind, body, start_ms FROM decisions WHERE session_id = %s ORDER BY position",
        [session_id],
    ).fetchall()
    tasks = conn.execute(
        "SELECT body, assignee, due_text, start_ms, done FROM tasks WHERE session_id = %s"
        " ORDER BY position",
        [session_id],
    ).fetchall()
    segments = (
        conn.execute(
            "SELECT start_ms, speaker, body FROM segments WHERE session_id = %s ORDER BY start_ms",
            [session_id],
        ).fetchall()
        if transcript
        else []
    )

    def at(row: dict) -> str | None:
        return None if row["start_ms"] is None else _clock(row["start_ms"])

    return {
        "id": str(session["id"]),
        "name": session["title"],
        "folder": session["folder"],
        "workspace": session["workspace"],
        "recorded_at": session["started_at"].isoformat(),
        "minutes": session["duration_ms"] and round(session["duration_ms"] / 60000, 1),
        "status": session["status"],
        "summary": session["summary"],
        "goals": [{"text": n["body"], "at": at(n)} for n in noted if n["kind"] == "goal"],
        "decisions": [{"text": n["body"], "at": at(n)} for n in noted if n["kind"] == "decision"],
        "tasks": [
            {
                "text": t["body"],
                "assignee": t["assignee"],
                "due": t["due_text"],
                "done": t["done"],
                "at": at(t),
            }
            for t in tasks
        ],
        "transcript": [
            {"at": _clock(g["start_ms"]), "speaker": g["speaker"], "text": g["body"]}
            for g in segments
        ],
    }


def markdown(data: dict) -> str:
    def said(item: dict) -> str:
        return f" ({item['at']})" if item["at"] else ""

    facts = [data["recorded_at"][:16].replace("T", " ")]
    if data["minutes"]:
        facts.append(f"{data['minutes']} minutes")
    if data["folder"]:
        facts.append(f"folder: {data['folder']}")
    out = [f"# {data['name'] or 'Recording'}", "", " · ".join(facts), ""]
    if data["summary"]:
        out += ["## Summary", "", data["summary"], ""]
    for title, key in (("Goals", "goals"), ("Decisions", "decisions")):
        if data[key]:
            out += [f"## {title}", "", *[f"- {i['text']}{said(i)}" for i in data[key]], ""]
    if data["tasks"]:
        out += ["## Tasks", ""]
        for t in data["tasks"]:
            who = ", ".join(v for v in (t["assignee"], t["due"]) if v)
            mark = "x" if t["done"] else " "
            out.append(f"- [{mark}] {t['text']}" + (f" ({who})" if who else "") + said(t))
        out.append("")
    if data["transcript"]:
        out += ["## Transcript", ""]
        for g in data["transcript"]:
            speaker = f"**{g['speaker']}:** " if g["speaker"] else ""
            out += [f"`{g['at']}` {speaker}{g['text']}", ""]
    return "\n".join(out).rstrip() + "\n"
