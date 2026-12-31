"""Turns an uploaded recording into 16 kHz mono PCM, in memory only."""

from pathlib import Path

import av
import numpy as np

SAMPLE_RATE = 16_000

# Uploads are untrusted. Without these limits FFmpeg would also open playlist formats
# (HLS, concat), which can make the server read other files or call other hosts.
DEMUXER_OPTIONS = {
    "format_whitelist": "aac,mov,mp3,wav,ogg,matroska,flac,amr,caf",
    "protocol_whitelist": "file",
}


class AudioRejected(Exception):
    """The recording can never be transcribed. `code` is safe to show to the user."""

    def __init__(self, code: str):
        super().__init__(code)
        self.code = code


def decode(source: Path, max_seconds: float) -> np.ndarray:
    """All samples as int16. One hour takes 115 MB of memory."""
    pcm = bytearray()
    try:
        with av.open(str(source), options=DEMUXER_OPTIONS) as container:
            if not container.streams.audio:
                raise AudioRejected("no_audio_track")
            resampler = av.AudioResampler(format="s16", layout="mono", rate=SAMPLE_RATE)
            for packet in container.demux(container.streams.audio[0]):
                try:
                    frames = packet.decode()
                except av.error.InvalidDataError:
                    continue  # a recording cut off by a crash ends in a broken frame
                for frame in frames:
                    for resampled in resampler.resample(frame):
                        pcm += resampled.to_ndarray().tobytes()
                if len(pcm) > max_seconds * SAMPLE_RATE * 2:
                    raise AudioRejected("too_long")
            for resampled in resampler.resample(None):
                pcm += resampled.to_ndarray().tobytes()
    except av.error.FFmpegError as error:
        raise AudioRejected("unreadable_audio") from error
    if not pcm:
        raise AudioRejected("unreadable_audio")
    return np.frombuffer(pcm, dtype=np.int16)
