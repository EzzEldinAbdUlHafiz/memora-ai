"""What the phone app sends and receives."""

from datetime import date, datetime
from typing import Literal
from uuid import UUID

from pydantic import BaseModel, Field, field_validator


class IdToken(BaseModel):
    id_token: str


class DevLogin(BaseModel):
    email: str


class SignIn(BaseModel):
    email: str = Field(max_length=200, pattern=r"^\s*[^@\s]+@[^@\s]+\s*$")
    password: str = Field(min_length=1, max_length=200)

    @field_validator("email")
    @classmethod
    def _same_however_typed(cls, email: str) -> str:
        return email.strip().lower()


class Register(SignIn):
    password: str = Field(min_length=10, max_length=200)


class AccessToken(BaseModel):
    access_token: str


class Workspace(BaseModel):
    id: UUID
    kind: Literal["personal", "business"]
    name: str
    role: Literal["owner", "member"] = "owner"
    owner_email: str | None = Field(None, description="Whose workspace it is, for one you joined.")
    members: int = 1


class Invite(BaseModel):
    code: str = Field(description="Typed once by the teammate in their app. Short-lived.")
    hours: int


class JoinCode(BaseModel):
    code: str = Field(min_length=1, max_length=40)


class Joined(BaseModel):
    workspace_id: UUID


class Member(BaseModel):
    user_id: UUID
    email: str | None
    role: Literal["owner", "member"]


class NewWebhook(BaseModel):
    url: str = Field(min_length=1, max_length=500)


class Webhook(BaseModel):
    url: str
    secret: str | None = Field(None, description="Only returned when the webhook is set.")
    last_status: str | None = None
    last_at: datetime | None = None


class Digest(BaseModel):
    id: UUID
    period_start: date
    period_end: date
    body: str
    created_at: datetime


class Me(BaseModel):
    id: UUID
    email: str | None
    workspaces: list[Workspace]


class NewSession(BaseModel):
    workspace_id: UUID
    started_at: datetime
    title: str | None = Field(None, max_length=200)
    consent_confirmed: Literal[True] = Field(
        description="The user confirmed that everyone present agreed to be recorded."
    )
    keep_audio: bool = Field(False, description="Keep the audio after it is transcribed.")


class Session(BaseModel):
    id: UUID
    workspace_id: UUID
    title: str | None
    started_at: datetime
    status: Literal["uploading", "queued", "transcribing", "ready", "failed"]
    error: str | None
    duration_ms: int | None
    transcribed_ms: int
    audio_deleted_at: datetime | None = Field(
        description="Set once the server's copy is gone. With status 'ready', the phone can"
        " delete its own copy."
    )
    summary: str | None = Field(None, description="Written by the user's assistant, if any.")
    folder_id: UUID | None = None
    keep_audio: bool = Field(
        False, description="With status 'ready' and no audio_deleted_at, the audio can be played."
    )


class Segment(BaseModel):
    start_ms: int
    end_ms: int
    speaker: str | None
    body: str


class Task(BaseModel):
    id: UUID
    session_id: UUID
    body: str
    assignee: str | None
    due_text: str | None
    start_ms: int | None = Field(description="The transcript line that proves it, if known.")
    done: bool


class TaskInList(Task):
    session_title: str | None
    started_at: datetime


class Decision(BaseModel):
    id: UUID
    body: str
    start_ms: int | None


class SessionWithTranscript(Session):
    segments: list[Segment]
    tasks: list[Task]
    decisions: list[Decision]
    goals: list[Decision]


class TaskDone(BaseModel):
    done: bool


class AssistantCode(BaseModel):
    code: str = Field(description="Typed once on the page that links an assistant. Short-lived.")
    minutes: int
    url: str | None = Field(description="The address to give the assistant, when one is set.")


class SessionChange(BaseModel):
    """Send only what changes. A folder_id of null takes the recording out of its folder."""

    title: str | None = Field(None, min_length=1, max_length=200)
    folder_id: UUID | None = None


class NewFolder(BaseModel):
    workspace_id: UUID
    name: str = Field(min_length=1, max_length=80)


class FolderName(BaseModel):
    name: str = Field(min_length=1, max_length=80)


class Folder(BaseModel):
    id: UUID
    name: str
    recordings: int


class UploadComplete(BaseModel):
    parts: int = Field(ge=1, le=10_000)


class SearchHit(BaseModel):
    session_id: UUID
    title: str | None
    started_at: datetime
    start_ms: int
    end_ms: int
    body: str
