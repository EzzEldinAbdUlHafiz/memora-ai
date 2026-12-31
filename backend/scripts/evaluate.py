"""Measures the running speech engine on your own clips.

    uv run python scripts/evaluate.py FOLDER [--limit N]

FOLDER holds audio files and a `refs.json`: [{"file": "clip1.m4a", "text": "what was said"}, ...].
Prints the word error rate, how many English words came out in Latin letters, and the speed.
Each result is saved in FOLDER/heard.json at once, so a stopped run continues where it was.
Delete that file to start again, for example after changing the model.
Spelling variants (أ/ا, ة/ه, ى/ي), punctuation and diacritics are not counted as errors.
"""

import argparse
import json
import re
import time
import unicodedata
from pathlib import Path

from memora.config import settings
from memora.speech.audio import SAMPLE_RATE, decode
from memora.speech.engine import connect

SPELLING = str.maketrans("أإآٱىةؤئ٠١٢٣٤٥٦٧٨٩", "اااايهوي0123456789", "ـ")


def words(text: str) -> list[str]:
    text = unicodedata.normalize("NFKC", text).lower().translate(SPELLING)
    text = "".join(c for c in text if not unicodedata.combining(c))
    text = re.sub(r"(?<=[ء-ي])(?=[a-z])|(?<=[a-z])(?=[ء-ي])", " ", text)
    return re.sub(r"[^\w\s]|_", " ", text.replace("'", "")).split()


def word_errors(expected: list[str], heard: list[str]) -> int:
    previous = list(range(len(heard) + 1))
    for i, a in enumerate(expected, 1):
        current = [i]
        for j, b in enumerate(heard, 1):
            current.append(min(previous[j] + 1, current[-1] + 1, previous[j - 1] + (a != b)))
        previous = current
    return previous[-1]


def latin(tokens: list[str]) -> int:
    return sum(bool(re.search("[a-z]", token)) for token in tokens)


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--limit", type=int)
    args = parser.parse_args()
    refs = json.loads((args.folder / "refs.json").read_text(encoding="utf-8"))[: args.limit]
    heard = transcribe_all(args.folder, [ref["file"] for ref in refs])
    report(refs, heard)


def transcribe_all(folder: Path, names: list[str]) -> dict[str, dict]:
    saved = folder / "heard.json"
    heard = json.loads(saved.read_text(encoding="utf-8")) if saved.exists() else {}
    engine = connect(settings().speech_url)
    for name in names:
        if name in heard:
            continue
        samples = decode(folder / name, max_seconds=30)
        started = time.perf_counter()
        text = engine.transcribe(samples)
        heard[name] = {
            "text": text,
            "work_seconds": time.perf_counter() - started,
            "audio_seconds": len(samples) / SAMPLE_RATE,
        }
        saved.write_text(json.dumps(heard, ensure_ascii=False, indent=1), encoding="utf-8")
    return heard


def report(refs: list[dict], heard: dict[str, dict]) -> None:
    errors = total = english_said = english_heard = 0
    for ref in refs:
        text = heard[ref["file"]]["text"]
        expected, got = words(ref["text"]), words(text)
        wrong = word_errors(expected, got)
        errors, total = errors + wrong, total + len(expected)
        english_said, english_heard = english_said + latin(expected), english_heard + latin(got)
        print(f"\n{ref['file']}: {wrong} of {len(expected)} wrong")
        print(f"  said:  {ref['text']}\n  heard: {text}")
    work = sum(heard[ref["file"]]["work_seconds"] for ref in refs)
    audio = sum(heard[ref["file"]]["audio_seconds"] for ref in refs)
    print(f"\n{len(refs)} clips, {audio:.0f} s of audio")
    print(f"Word error rate: {errors / total:.1%} ({errors} of {total} words)")
    print(f"Words in Latin letters: {english_heard} heard, {english_said} said")
    print(f"Speed: {work / audio:.2f} s of work per second of audio")


if __name__ == "__main__":
    main()
