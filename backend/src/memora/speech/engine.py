"""QwenCleo-ASR, served by a local audio.cpp process."""

import io
import json
import subprocess
import wave
from pathlib import Path
from urllib.parse import urlsplit

import httpx
import numpy as np

from ..config import HOME, Settings
from .audio import SAMPLE_RATE

MODEL_ID = "qwencleo"


class SpeechEngineUnavailable(Exception):
    """The engine is down, busy or failed. Trying again later may work."""


def connect(url: str) -> "QwenCleo":
    # The first request also loads the model, which takes minutes on a slow disk.
    return QwenCleo(httpx.Client(base_url=url, timeout=httpx.Timeout(900, connect=5)))


class QwenCleo:
    def __init__(self, http: httpx.Client):
        self._http = http

    def transcribe(self, samples: np.ndarray) -> str:
        try:
            response = self._http.post(
                "/v1/audio/transcriptions",
                data={"model": MODEL_ID, "language": "Arabic"},
                files={"file": ("piece.wav", _wav(samples), "audio/wav")},
            )
            response.raise_for_status()
            return response.json()["text"].strip()
        except (httpx.HTTPError, ValueError, KeyError) as error:
            raise SpeechEngineUnavailable(type(error).__name__) from error


def _wav(samples: np.ndarray) -> bytes:
    buffer = io.BytesIO()
    with wave.open(buffer, "wb") as out:
        out.setnchannels(1)
        out.setsampwidth(2)
        out.setframerate(SAMPLE_RATE)
        out.writeframes(np.asarray(samples, dtype="<i2").tobytes())
    return buffer.getvalue()


def write_server_config(config: Settings) -> Path:
    address = urlsplit(config.speech_url)
    path = HOME / "speech-server.json"
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(
        json.dumps(
            {
                "host": address.hostname,
                "port": address.port,
                "backend": config.speech_backend,
                "threads": config.speech_threads,
                "lazy_load": True,
                "idle_unload_ms": config.speech_idle_unload_minutes * 60_000,
                "models": [
                    {
                        "id": MODEL_ID,
                        "family": "qwen3_asr",
                        "path": config.speech_model.as_posix(),
                        "task": "asr",
                        "mode": "offline",
                        # The model misdetects languages when quantized, so Arabic is fixed.
                        # English words still come out in Latin letters.
                        "default_request_options": {"language": "Arabic", "max_tokens": 448},
                    }
                ],
            },
            indent=2,
        )
    )
    return path


def run_server(config: Settings) -> int:
    for needed in (config.speech_binary, config.speech_model):
        if not needed.exists():
            raise SystemExit(
                f"Missing {needed}. See README.md, section 'Install the speech engine'."
            )
    return subprocess.call(
        [str(config.speech_binary), "--config", str(write_server_config(config)), "--no-ui"]
    )
