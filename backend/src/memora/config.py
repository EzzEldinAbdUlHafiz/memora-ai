from functools import lru_cache
from pathlib import Path

from pydantic_settings import BaseSettings, SettingsConfigDict

HOME = Path.home() / ".memora"


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_prefix="MEMORA_", env_file=".env", extra="ignore")

    # Database. The admin URL is only used by `memora migrate`.
    admin_database_url: str = ""
    database_url: str
    app_db_password: str = ""

    # Sign-in. A provider is switched on by giving it at least one client ID.
    google_client_ids: list[str] = []
    apple_client_ids: list[str] = []
    session_days: int = 30
    # Signs anyone in without a password. Local development only.
    dev_login: bool = False
    # Where the phone app's pages are served from.
    cors_origins: list[str] = ["capacitor://localhost", "https://localhost"]

    # The public https address of `memora mcp-public`, for assistants outside this machine.
    public_url: str | None = None

    # Audio
    audio_dir: Path = HOME / "audio"
    max_part_mb: int = 95  # Cloudflare Tunnel rejects bodies over 100 MB
    max_audio_mb: int = 500
    max_audio_hours: float = 4
    audio_max_age_hours: float = 24

    # Speech engine (audio.cpp running QwenCleo-ASR)
    speech_url: str = "http://127.0.0.1:8090"
    speech_binary: Path = HOME / "engine/audiocpp-v0.9.9-portable/audiocpp_server.exe"
    speech_model: Path = HOME / "models/qwencleo-asr-q8_0.gguf"
    speech_backend: str = "cpu"  # "cuda" on a machine with an NVIDIA card
    speech_threads: int = 4
    speech_idle_unload_minutes: int = 10


@lru_cache
def settings() -> Settings:
    return Settings()
