import io
import wave
from pathlib import Path

import httpx
import numpy as np
import pytest

from memora.speech import pieces
from memora.speech.audio import SAMPLE_RATE, AudioRejected, decode
from memora.speech.engine import QwenCleo, SpeechEngineUnavailable

CONVERSATION = Path(__file__).parent / "data/conversation.aac"
FRAMES_PER_SECOND = SAMPLE_RATE / pieces.FRAME


def test_decodes_phone_audio_to_16k_mono():
    samples = decode(CONVERSATION, max_seconds=60)
    assert samples.dtype == np.int16
    assert len(samples) / SAMPLE_RATE == pytest.approx(37.3, abs=0.2)


def test_recording_cut_off_by_a_crash_keeps_everything_before_the_cut(tmp_path):
    data = CONVERSATION.read_bytes()
    position = 0
    for _ in range(300):  # each ADTS frame stores its own length and holds 1024 samples
        position += int.from_bytes(data[position + 3 : position + 6]) >> 5 & 0x1FFF
    broken = tmp_path / "broken"
    broken.write_bytes(data[: position + 40])
    assert len(decode(broken, max_seconds=60)) == pytest.approx(300 * 1024, abs=1024)


def test_playlist_cannot_make_the_server_open_other_files(tmp_path):
    playlist = tmp_path / "playlist"
    playlist.write_text(
        f"#EXTM3U\n#EXT-X-TARGETDURATION:40\n#EXTINF:37,\n{CONVERSATION.as_uri()}\n#EXT-X-ENDLIST\n"
    )
    with pytest.raises(AudioRejected, match="unreadable_audio"):
        decode(playlist, max_seconds=60)


@pytest.mark.parametrize(
    ("content", "limit", "code"),
    [
        (b"not audio at all" * 100, 60, "unreadable_audio"),
        (CONVERSATION.read_bytes(), 5, "too_long"),
    ],
)
def test_rejects_unusable_audio(tmp_path, content, limit, code):
    file = tmp_path / "upload"
    file.write_bytes(content)
    with pytest.raises(AudioRejected, match=code):
        decode(file, max_seconds=limit)


def test_real_speech_is_covered_and_long_silence_is_skipped():
    cut = pieces.cut_pieces(decode(CONVERSATION, max_seconds=60))
    # The speakers talk from 0.5 to 14.6 s and from 17.2 to 36.8 s.
    assert [(p.start_ms / 1000, p.end_ms / 1000) for p in cut] == [
        (pytest.approx(0.8, abs=0.5), pytest.approx(14.6, abs=0.5)),
        (pytest.approx(17.2, abs=0.5), pytest.approx(36.9, abs=0.5)),
    ]


def test_silence_gives_no_pieces():
    assert pieces.cut_pieces(np.zeros(SAMPLE_RATE * 5, dtype=np.int16)) == []


def test_nonstop_speech_is_cut_at_its_quietest_moments(monkeypatch):
    speech = np.full(round(70 * FRAMES_PER_SECOND), 0.9, dtype=np.float32)
    quiet = [round(second * FRAMES_PER_SECOND) for second in (20, 40)]
    speech[quiet] = 0.4
    monkeypatch.setattr(pieces, "speech_probabilities", lambda samples: speech)

    cut = pieces.cut_pieces(np.zeros(len(speech) * pieces.FRAME, dtype=np.int16))

    assert cut[0].start == 0 and cut[-1].end == len(speech) * pieces.FRAME
    assert [a.end for a in cut[:-1]] == [b.start for b in cut[1:]]
    assert [p.end for p in cut[:2]] == [(frame + 1) * pieces.FRAME for frame in quiet]
    assert max(p.end - p.start for p in cut) <= pieces.MAX_PIECE_S * SAMPLE_RATE


def _engine(handler) -> QwenCleo:
    return QwenCleo(
        httpx.Client(base_url="http://speech.test", transport=httpx.MockTransport(handler))
    )


def test_engine_sends_wav_with_arabic_fixed_and_returns_the_text():
    seen = {}

    def handler(request: httpx.Request) -> httpx.Response:
        seen["body"] = request.read()
        return httpx.Response(200, json={"text": " الـ meeting بكرة \n"})

    assert _engine(handler).transcribe(np.arange(800, dtype=np.int16)) == "الـ meeting بكرة"
    body = seen["body"]
    assert b'name="language"\r\n\r\nArabic\r\n' in body
    with wave.open(io.BytesIO(body[body.index(b"RIFF") :])) as sent:
        assert (sent.getframerate(), sent.getnchannels(), sent.getsampwidth()) == (16000, 1, 2)
        assert sent.readframes(800) == np.arange(800, dtype="<i2").tobytes()


@pytest.mark.parametrize(
    "reply", [httpx.Response(503), httpx.Response(200, text="oops"), httpx.Response(200, json={})]
)
def test_engine_failure_is_reported_as_unavailable(reply):
    with pytest.raises(SpeechEngineUnavailable):
        _engine(lambda request: reply).transcribe(np.zeros(16, dtype=np.int16))
