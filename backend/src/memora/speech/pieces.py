"""Finds speech with Silero VAD and cuts it into pieces the speech model can handle.

QwenCleo-ASR returns no timestamps, so the start and end of each piece are the
timestamps the user sees. Shorter pieces give finer jumps; longer ones give the
model more context.
"""

from functools import lru_cache
from importlib.resources import files
from typing import NamedTuple

import numpy as np
import onnxruntime

from .audio import SAMPLE_RATE

FRAME = 512  # the only window size the model accepts at 16 kHz (32 ms)
CONTEXT = 64

SPEECH_ON = 0.5
SPEECH_OFF = 0.35
MIN_SPEECH_S = 0.25
MIN_SILENCE_S = 0.3
PADDING_S = 0.2

MAX_PIECE_S = 28.0  # audio.cpp starts splitting at 30 s
GOOD_PIECE_S = 8.0  # long enough to end at the next clear pause
CLEAR_PAUSE_S = 0.7


class Piece(NamedTuple):
    start: int  # samples
    end: int

    @property
    def start_ms(self) -> int:
        return self.start * 1000 // SAMPLE_RATE

    @property
    def end_ms(self) -> int:
        return self.end * 1000 // SAMPLE_RATE


@lru_cache
def _model() -> onnxruntime.InferenceSession:
    options = onnxruntime.SessionOptions()
    options.inter_op_num_threads = options.intra_op_num_threads = 1
    path = files("memora.speech") / "assets" / "silero_vad_16k.onnx"
    return onnxruntime.InferenceSession(
        str(path), sess_options=options, providers=["CPUExecutionProvider"]
    )


def speech_probabilities(samples: np.ndarray) -> np.ndarray:
    """Probability of speech for each 32 ms frame."""
    model = _model()
    state = np.zeros((2, 1, 128), dtype=np.float32)
    rate = np.array(SAMPLE_RATE, dtype=np.int64)
    window = np.zeros((1, CONTEXT + FRAME), dtype=np.float32)
    result = np.empty(-(-len(samples) // FRAME), dtype=np.float32)
    for i in range(len(result)):
        frame = samples[i * FRAME : (i + 1) * FRAME]
        window[0, :CONTEXT] = window[0, -CONTEXT:]
        window[0, CONTEXT:] = 0
        window[0, CONTEXT : CONTEXT + len(frame)] = frame / np.float32(32768)
        output, state = model.run(None, {"input": window, "state": state, "sr": rate})
        result[i] = output[0, 0]
    return result


def _frames(seconds: float) -> int:
    return round(seconds * SAMPLE_RATE / FRAME)


def speech_regions(probabilities: np.ndarray) -> list[tuple[int, int]]:
    """Frame ranges that contain speech, ignoring clicks and very short pauses."""
    regions: list[tuple[int, int]] = []
    start = last_voiced = None
    for i, probability in enumerate(probabilities):
        if start is None:
            if probability >= SPEECH_ON:
                start = last_voiced = i
        elif probability >= SPEECH_OFF:
            last_voiced = i
        elif i - last_voiced >= _frames(MIN_SILENCE_S):
            regions.append((start, last_voiced + 1))
            start = None
    if start is not None:
        regions.append((start, last_voiced + 1))
    return [(a, b) for a, b in regions if b - a >= _frames(MIN_SPEECH_S)]


def _split_long(region: tuple[int, int], probabilities: np.ndarray) -> list[tuple[int, int]]:
    """Cut non-stop speech at its quietest frame so that no part exceeds the limit."""
    limit = _frames(MAX_PIECE_S - 2 * PADDING_S)
    start, end = region
    parts = []
    while end - start > limit:
        search_from = start + limit // 2
        cut = search_from + int(np.argmin(probabilities[search_from : start + limit])) + 1
        parts.append((start, cut))
        start = cut
    return [*parts, (start, end)]


def cut_pieces(samples: np.ndarray) -> list[Piece]:
    probabilities = speech_probabilities(samples)
    limit = _frames(MAX_PIECE_S - 2 * PADDING_S)
    merged: list[tuple[int, int]] = []
    for region in speech_regions(probabilities):
        for start, end in _split_long(region, probabilities):
            if merged:
                first, last = merged[-1]
                finished = last - first >= _frames(GOOD_PIECE_S) and start - last >= _frames(
                    CLEAR_PAUSE_S
                )
                if not finished and end - first <= limit:
                    merged[-1] = (first, end)
                    continue
            merged.append((start, end))

    # Pad into the surrounding silence, but never past the middle of a shared gap.
    padding = int(PADDING_S * SAMPLE_RATE)
    pieces = []
    for i, (start, end) in enumerate(merged):
        gap_before = start - merged[i - 1][1] if i else start
        gap_after = merged[i + 1][0] - end if i + 1 < len(merged) else len(probabilities) - end
        before = min(padding, gap_before * FRAME // (2 if i else 1))
        after = min(padding, gap_after * FRAME // (2 if i + 1 < len(merged) else 1))
        pieces.append(Piece(start * FRAME - before, min(end * FRAME + after, len(samples))))
    return pieces
