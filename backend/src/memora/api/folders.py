"""Folders group recordings inside one workspace, for example one per company."""

from uuid import UUID

from fastapi import APIRouter, HTTPException
from psycopg.errors import InsufficientPrivilege, UniqueViolation

from ..auth import CurrentUser
from ..db import as_user
from .schemas import (
    Folder,
    FolderName,
    NewFolder,
)

router = APIRouter(prefix="/v1")


@router.get("/folders")
def list_folders(user_id: CurrentUser, workspace_id: UUID) -> list[Folder]:
    with as_user(user_id) as conn:
        return conn.execute(
            "SELECT f.id, f.name, count(s.id) AS recordings FROM folders f"
            " LEFT JOIN sessions s ON s.folder_id = f.id WHERE f.workspace_id = %s"
            " GROUP BY f.id ORDER BY lower(f.name)",
            [workspace_id],
        ).fetchall()


@router.post("/folders", status_code=201)
def create_folder(body: NewFolder, user_id: CurrentUser) -> Folder:
    with as_user(user_id) as conn:
        try:
            row = conn.execute(
                "INSERT INTO folders (workspace_id, name) VALUES (%s, %s) RETURNING id, name",
                [body.workspace_id, body.name.strip()],
            ).fetchone()
        except InsufficientPrivilege as error:
            raise HTTPException(404, "workspace_not_found") from error
        except UniqueViolation as error:
            raise HTTPException(409, "folder_exists") from error
    return Folder(**row, recordings=0)


@router.patch("/folders/{folder_id}", status_code=204)
def rename_folder(folder_id: UUID, body: FolderName, user_id: CurrentUser) -> None:
    with as_user(user_id) as conn:
        try:
            changed = conn.execute(
                "UPDATE folders SET name = %s WHERE id = %s", [body.name.strip(), folder_id]
            )
        except UniqueViolation as error:
            raise HTTPException(409, "folder_exists") from error
        if not changed.rowcount:
            raise HTTPException(404, "folder_not_found")


@router.delete("/folders/{folder_id}", status_code=204)
def delete_folder(folder_id: UUID, user_id: CurrentUser) -> None:
    """The recordings in it are kept; they just no longer have a folder."""
    with as_user(user_id) as conn:
        if not conn.execute("DELETE FROM folders WHERE id = %s", [folder_id]).rowcount:
            raise HTTPException(404, "folder_not_found")
