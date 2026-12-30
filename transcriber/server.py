"""Local speech-to-text. Audio never leaves this machine. Listens on 127.0.0.1 only."""
import difflib, gc, json, os, re, tempfile, threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

from faster_whisper import WhisperModel
from faster_whisper.audio import decode_audio
from faster_whisper.vad import VadOptions, get_speech_timestamps

MODEL = os.environ.get("WHISPER_MODEL", "deepdml/faster-whisper-large-v3-turbo-ct2")
DEVICE = os.environ.get("WHISPER_DEVICE", "cuda")
COMPUTE = os.environ.get("WHISPER_COMPUTE", "int8_float16" if DEVICE == "cuda" else "int8")
# Whisper picks one language per recording and spells the other one phonetically.
# This example, applied to every part, keeps English words in English letters inside Arabic speech.
HINT = os.environ.get("WHISPER_HINT", "كلام مصري مختلط بالإنجليزي: عندنا meeting بكرة، والـ manager عايز الـ report على الـ email قبل الـ deadline.")
lock = threading.Lock()


RATE = 16000


def passages(words, min_chars=200, max_gap=2.0):
    """Groups (start, end, text) words into passages long enough to search and cite, ending at a sentence where possible."""
    out = []
    for start, end, text in words:
        last = out[-1] if out else None
        done = last and (start - last["end"] > max_gap or (len(last["text"]) >= min_chars and re.search(r"[.!?؟…]$", last["text"])) or len(last["text"]) >= 2 * min_chars)
        if last and not done:
            last["text"] += text
            last["end"] = round(end, 2)
        else:
            out.append({"start": round(start, 2), "end": round(end, 2), "text": text})
    return [{**p, "text": p["text"].strip()} for p in out if p["text"].strip()]


def unheard(audio, words):
    """Moments with speech but no words. Whisper sometimes skips a phrase, mostly when the language changes."""
    speech = [(x["start"] / RATE, x["end"] / RATE) for x in get_speech_timestamps(audio, VadOptions(min_silence_duration_ms=100, speech_pad_ms=0, min_speech_duration_ms=100))]
    edges = [0, *(t for w in words for t in (w.start, w.end)), len(audio) / RATE]
    first = 0
    for n in range(0, len(edges), 2):
        start, end = edges[n], edges[n + 1]
        while first < len(speech) and speech[first][1] <= start:
            first += 1
        total, k = 0, first
        while k < len(speech) and speech[k][0] < end:
            total += max(0, min(end, speech[k][1]) - max(start, speech[k][0]))
            k += 1
        if total >= 0.35:
            yield n // 2, start, end


# Whisper learned from subtitles and sometimes writes these over silence or a goodbye. Nobody says them in a meeting.
FAKE = re.compile(r"(?:اشتركوا في القناة|اشترك في القناة|لا تنسوا الاشتراك|ترجمة نانسي قنقر|شكرا للمشاهدة|شكراً للمشاهدة|thanks? (?:you )?for watching|please subscribe|subtitles by)[.!?؟]*", re.I)


def plain(word):
    return re.sub(r"[^\w]|[\u064B-\u0652\u0640]", "", word.lower()).translate(str.maketrans("أإآىة", "ااايه"))


def recognise(model, audio):
    def run(part, **options):
        segments, info = model.transcribe(part, beam_size=5, condition_on_previous_text=False, hotwords=HINT or None, **options)
        return list(segments), info

    # The first pass is the most accurate text. The second has a time for every word, which shows what was skipped.
    best, info = run(audio, vad_filter=True)
    if not best:
        return [], info
    timed = [w for s in run(audio, vad_filter=True, word_timestamps=True, language=info.language)[0] for w in s.words]
    second = [(w.start, w.end, w.word, w.probability) for w in timed]
    for n, start, end in reversed(list(unheard(audio, timed))[:300]):
        # Listen again with two seconds around the gap, and keep only words from inside it.
        offset = max(0, start - 2)
        again = [w for s in run(audio[int(offset * RATE):int((end + 2) * RATE)], language=info.language, word_timestamps=True)[0] for w in s.words]
        second[n:n] = [(offset + w.start, offset + w.end, w.word, w.probability) for w in again if start - 0.1 <= offset + (w.start + w.end) / 2 <= end + 0.1]

    first = [(s, w) for s in best for w in s.text.split()]
    out, clock = [], best[0].start
    for kind, a, b, c, d in difflib.SequenceMatcher(None, [plain(w) for _, w in first], [plain(w[2]) for w in second], autojunk=False).get_opcodes():
        if kind == "insert":  # only the second pass heard this: keep it when it is a phrase and the model was sure
            text = "".join(w[2] for w in second[c:d])
            if d - c >= 2 and sum(w[3] for w in second[c:d]) / (d - c) >= 0.6 and not FAKE.search(text):
                out.extend((s, e, w if w.startswith(" ") else " " + w) for s, e, w, _ in second[c:d])
                clock = second[d - 1][1]
            continue
        for n in range(a, b):
            segment, word = first[n]
            if kind == "equal":
                start, clock = second[c + n - a][:2]
            else:  # heard differently in the two passes: keep the first, timed from its neighbours
                start = clock = max(clock, segment.start) if kind == "delete" or c == d else max(clock, second[min(c + n - a, d - 1)][0])
            out.append((start, max(start, clock), " " + word))
    return out, info


def transcribe(path):
    with lock:  # one job at a time; the GPU memory is freed afterwards for the language model
        audio = decode_audio(path, sampling_rate=RATE)
        model = WhisperModel(MODEL, device=DEVICE, compute_type=COMPUTE)
        try:
            words, info = recognise(model, audio)
            return {"language": info.language, "duration": round(info.duration, 2), "segments": [{"start": float(p["start"]), "end": float(p["end"]), "text": text} for p in passages(words) if (text := FAKE.sub("", p["text"]).strip())]}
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
