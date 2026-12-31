"""Tasks the user's assistant found in recordings."""

from uuid import UUID

from fastapi import APIRouter, HTTPException

from ..auth import CurrentUser
from ..db import as_user
from .schemas import (
    TaskDone,
    TaskInList,
)

router = APIRouter(prefix="/v1")


TASK_COLUMNS = "t.id, t.session_id, t.body, t.assignee, t.due_text, t.start_ms, t.done"


@router.get("/tasks")
def list_tasks(
    user_id: CurrentUser, workspace_id: UUID, folder_id: UUID | None = None
) -> list[TaskInList]:
    with as_user(user_id) as conn:
        return conn.execute(
            f"SELECT {TASK_COLUMNS}, s.title AS session_title, s.started_at"
            " FROM tasks t JOIN sessions s ON s.id = t.session_id WHERE t.workspace_id = %s"
            " AND (%s::uuid IS NULL OR s.folder_id = %s)"
            " ORDER BY s.started_at DESC, t.position LIMIT 500",
            [workspace_id, folder_id, folder_id],
        ).fetchall()


@router.patch("/tasks/{task_id}", status_code=204)
def tick_task(task_id: UUID, body: TaskDone, user_id: CurrentUser) -> None:
    with as_user(user_id) as conn:
        changed = conn.execute("UPDATE tasks SET done = %s WHERE id = %s", [body.done, task_id])
        if not changed.rowcount:
            raise HTTPException(404, "task_not_found")
