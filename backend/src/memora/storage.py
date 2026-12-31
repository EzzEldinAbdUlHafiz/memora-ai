"""Audio on disk: <audio_dir>/<user id>/<session id>/. Temporary, unless the user chose to keep it.

Folder names come only from UUIDs, never from file names sent by a client.
The user is the one who recorded; use `sessions.created_by` once workspaces can be shared.
"""

import shutil
import time
from collections.abc import Iterator
from pathlib import Path
from typing import Self
from uuid import UUID, uuid4

from .config import settings


class UploadTooLarge(Exception):
    pass


def session_dir(user_id: UUID, session_id: UUID) -> Path:
    return settings().audio_dir / str(user_id) / str(session_id)


def _parts(folder: Path) -> dict[int, Path]:
    return {int(p.stem.removeprefix("part-")): p for p in folder.glob("part-*.bin")}


class PartWriter:
    """Writes one upload part, which only becomes visible once it is complete."""

    def __init__(self, folder: Path, number: int):
        folder.mkdir(parents=True, exist_ok=True)
        others = sum(p.stat().st_size for n, p in _parts(folder).items() if n != number)
        self._room = min(settings().max_part_mb << 20, (settings().max_audio_mb << 20) - others)
        self._target = folder / f"part-{number:05}.bin"
        self._temporary = folder / f"{uuid4()}.tmp"

    def __enter__(self) -> Self:
        self._file = self._temporary.open("wb")
        return self

    def write(self, data: bytes) -> None:
        self._room -= len(data)
        if self._room < 0:
            raise UploadTooLarge
        self._file.write(data)

    def __exit__(self, failed, *_) -> None:
        self._file.close()
        if failed:
            self._temporary.unlink()
        else:
            self._temporary.replace(self._target)


def has_all_parts(folder: Path, count: int) -> bool:
    return sorted(_parts(folder)) == list(range(1, count + 1))


def has_audio(folder: Path) -> bool:
    return (folder / "recording").exists() or bool(_parts(folder))


def join_parts(folder: Path) -> Path:
    """Join the parts, in order, into one recording. Safe to repeat after a crash."""
    recording = folder / "recording"
    parts = _parts(folder)
    if not recording.exists():
        temporary = folder / f"{uuid4()}.tmp"
        with temporary.open("wb") as out:
            for number in sorted(parts):
                with parts[number].open("rb") as part:
                    shutil.copyfileobj(part, out)
        temporary.replace(recording)
    for part in parts.values():
        part.unlink()
    return recording


def keep_audio(folder: Path) -> None:
    """Set the transcribed recording aside so it is never cleaned up. Safe to repeat."""
    if (folder / "recording").exists():
        (folder / "recording").replace(folder / "kept")


def kept_audio(folder: Path) -> Path | None:
    return folder / "kept" if (folder / "kept").exists() else None


def delete_audio(folder: Path) -> None:
    """Delete a session's audio and confirm that it is gone."""
    if folder.exists():
        shutil.rmtree(folder)
    if folder.exists():
        raise OSError(f"audio still present in {folder}")


def delete_user_audio(user_id: UUID) -> None:
    delete_audio(settings().audio_dir / str(user_id))


def expired_sessions() -> Iterator[tuple[UUID, UUID]]:
    """(user, session) for audio last written longer ago than the allowed age."""
    oldest = time.time() - settings().audio_max_age_hours * 3600
    for folder in settings().audio_dir.glob("*/*"):
        if kept_audio(folder):
            continue
        if max(p.stat().st_mtime for p in [folder, *folder.iterdir()]) < oldest:
            yield UUID(folder.parent.name), UUID(folder.name)
