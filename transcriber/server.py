"""Local speech-to-text. Audio never leaves this machine. Listens on 127.0.0.1 only."""
import gc, json, os, tempfile, threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

from faster_whisper import WhisperModel

MODEL = os.environ.get("WHISPER_MODEL", "deepdml/faster-whisper-large-v3-turbo-ct2")
DEVICE = os.environ.get("WHISPER_DEVICE", "cuda")
COMPUTE = os.environ.get("WHISPER_COMPUTE", "int8_float16" if DEVICE == "cuda" else "int8")
# Whisper picks one language per recording and spells the other one phonetically.
# This example, applied to every part, keeps English words in English letters inside Arabic speech.
HINT = os.environ.get("WHISPER_HINT", "كلام مصري مختلط بالإنجليزي: عندنا meeting بكرة، والـ manager عايز الـ report على الـ email قبل الـ deadline.")
lock = threading.Lock()


def merge(segments, min_chars=200, max_gap=2.0):
    """Joins short pieces into passages long enough to search and cite."""
    out = []
    for s in segments:
        text = s.text.strip()
        if not text:
            continue
        last = out[-1] if out else None
        if last and len(last["text"]) < min_chars and s.start - last["end"] <= max_gap:
            last["text"] += " " + text
            last["end"] = round(s.end, 2)
        else:
            out.append({"start": round(s.start, 2), "end": round(s.end, 2), "text": text})
    return out


def transcribe(path):
    with lock:  # one job at a time; the GPU memory is freed afterwards for the language model
        model = WhisperModel(MODEL, device=DEVICE, compute_type=COMPUTE)
        try:
            segments, info = model.transcribe(path, vad_filter=True, beam_size=5, condition_on_previous_text=False, hotwords=HINT or None)
            return {"language": info.language, "duration": round(info.duration, 2), "segments": merge(segments)}
        finally:
            del model
            gc.collect()


class Handler(BaseHTTPRequestHandler):
    def reply(self, code, body):
        data = json.dumps(body, ensure_ascii=False).encode()
        self.send_response(code)
        self.send_header("content-type", "application/json")
        self.send_header("content-length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        self.reply(200, {"ok": True}) if self.path == "/health" else self.reply(404, {})

    def do_POST(self):
        if self.path != "/transcribe":
            return self.reply(404, {})
        left = int(self.headers.get("content-length", 0))
        with tempfile.NamedTemporaryFile(suffix=".audio") as f:
            while left > 0:
                part = self.rfile.read(min(left, 1 << 20))
                if not part:
                    return self.reply(400, {"error": "upload was cut short"})
                f.write(part)
                left -= len(part)
            f.flush()
            try:
                self.reply(200, transcribe(f.name))
            except Exception as e:
                self.reply(500, {"error": str(e)[:300]})

    def log_message(self, *_):
        pass


if __name__ == "__main__":
    port = int(os.environ.get("WHISPER_PORT", 8090))
    print(f"transcriber on 127.0.0.1:{port} ({MODEL}, {DEVICE}, {COMPUTE})", flush=True)
    ThreadingHTTPServer(("127.0.0.1", port), Handler).serve_forever()
