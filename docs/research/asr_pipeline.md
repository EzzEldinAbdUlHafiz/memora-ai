# Self-hosted transcription pipeline for Egyptian Arabic + English meetings (state as of 30 December 2026)

> Scope update: stock Whisper is no longer the assumed model (the accuracy research puts it at roughly 55–66% WER on Egyptian code-switching). Sections A–G cover the three candidates and give the two recommended pipelines. Sections 1–8 are the earlier faster-whisper work, kept as runtime/VAD/diarization reference and as a Whisper fallback. Nothing below was executed: code is assembled from reading source and docs.

## A. Candidates at a glance, and how to serve each

### Takeaway
All three now have C++/GGUF CPU routes. Cohere Transcribe 2.0 is by far the simplest to ship (one model, native word timestamps, no prompting); QwenCleo adds a context prompt but needs a separate aligner; Jais is the heaviest and its GGUF route needs a patched llama.cpp.

### Cited Findings
| | QwenCleo-ASR | Jais-ASR | Cohere Transcribe 2.0 |
|---|---|---|---|
| Base / size | Qwen3-ASR-1.7B fine-tune; 4.08 GB safetensors | Jais-3-4B based; 11.4 GB bf16 | 2B Conformer encoder-decoder; 4.29 GB |
| Licence | Apache-2.0 | Apache-2.0 | Apache-2.0 |
| Card | [HF](https://huggingface.co/mohammedaly22/QwenCleo-ASR) | [HF](https://huggingface.co/IFM/Jais-ASR) | [HF](https://huggingface.co/CohereLabs/cohere-transcribe-2.0) |

**QwenCleo-ASR serving**
- `qwen-asr` package (transformers or vLLM backend) or the `qwencleo-asr` wrapper — [card](https://huggingface.co/mohammedaly22/QwenCleo-ASR)
- `qwen-asr` 0.0.6 pins `transformers==4.57.6`, `accelerate==1.12.0` — [pyproject](https://github.com/QwenLM/Qwen3-ASR/blob/7c6daf77a2421100f5fb066495372c00129d39ff/pyproject.toml)
- vLLM: the current docs list `Qwen3ASRForConditionalGeneration` under Transcription — [supported models](https://docs.vllm.ai/en/latest/models/supported_models.html). The wrapper's guide still says to install a cu129 nightly and needs an Ampere-or-newer GPU (FlashInfer does not run on T4) — [vllm_serve.md](https://github.com/MohammedAly22/qwencleo-asr/blob/main/server/vllm_serve.md). Whether stable 0.36.0 works is UNVERIFIED.
- GGUF, four independent conversions (so a fine-tuned Qwen3-ASR **can** be converted):
  - Model author, for audio.cpp (Apache-2.0): Q8_0 2.48 GB, F16 4.09 GB — [card](https://huggingface.co/mohammedaly22/QwenCleo-ASR-GGUF)
  - transcribe.cpp (MIT) Q8_0, third party, "no independent Egyptian WER or speed is claimed" — [card](https://huggingface.co/reomar15/QwenCleo-ASR-transcribe-cpp-GGUF)
  - llama.cpp Q8_0 text model + F16 mmproj, third party — [card](https://huggingface.co/bluewake-labs/QwenCleo-ASR-GGUF)
  - CrispASR (MIT) supports Qwen3-ASR-1.7B and fine-tunes of it; no QwenCleo GGUF listed there — [README](https://github.com/CrispStrobe/CrispASR)
- llama.cpp merged Qwen3-ASR audio support on 12 April 2026; the PR processes audio in 30 s chunks "for simplicity" — [PR #19441](https://github.com/ggml-org/llama.cpp/pull/19441)
- Conversion fidelity (author's 16 clips, 75 s): WER PyTorch bf16 8.8%, fp16 9.3%, audio.cpp F16 10.6%, Q8_0 10.2%; author calls differences under ~2 points noise — [GGUF card](https://huggingface.co/mohammedaly22/QwenCleo-ASR-GGUF)

**Jais-ASR serving**
- transformers with `trust_remote_code=True` (card pins `transformers==5.16.1`) — [card](https://huggingface.co/IFM/Jais-ASR)
- vLLM plugin with OpenAI-compatible endpoint; tested with `vllm==0.23.0`, `transformers==5.5.4` — [plugin README](https://huggingface.co/IFM/Jais-ASR/blob/main/vllm_plugin/README.md)
- Official GGUF for a **fork** of llama.cpp plus a patch file — [Jais-ASR-GGUF](https://huggingface.co/IFM/Jais-ASR-GGUF). Also CrispASR backend `jais-asr` with [cstr/jais-asr-GGUF](https://huggingface.co/cstr/jais-asr-GGUF) (F16 11.45, Q8_0 6.09, Q4_K 3.24 GB) — [CrispASR README](https://github.com/CrispStrobe/CrispASR)
- Other official quantizations: W4A16-AWQ (5.83 GB), FP8, MLX — [AWQ repo](https://huggingface.co/IFM/Jais-ASR-W4A16-AWQ)

**Cohere Transcribe 2.0 serving**
- transformers ≥ 5.27.0, Python 3.11+; vLLM via the [-vllm weights repo](https://huggingface.co/CohereLabs/cohere-transcribe-2.0-vllm) and Docker image `vllm/vllm-openai:cohere-asr-v2`; `fast-gpu-asr`; `mlx-audio`; CrispASR — [card](https://huggingface.co/CohereLabs/cohere-transcribe-2.0)
- GGUF: [transcribe.cpp](https://huggingface.co/handy-computer/cohere-transcribe-2.0-gguf) (Q4_K_M 1.40 to F16 4.34 GB, word timestamps), [CrispASR](https://huggingface.co/cstr/cohere-transcribe-2.0-GGUF) (word timestamps), [llama.cpp](https://huggingface.co/ggml-org/cohere-transcribe-2.0-GGUF) (**no** word timestamps or forced alignment)
- audio.cpp v0.9.8 added Cohere Transcribe 2.0 with word timestamps and forced alignment — [README](https://github.com/0xShug0/audio.cpp)

### Inferences
- The three need different `transformers` versions (4.57.6 / 5.16.1 / ≥5.27.0). Give each its own container or virtualenv; C++ runtimes avoid the problem.
- transcribe.cpp is the one C++ runtime that covers Cohere and QwenCleo with published CPU timings.

### Gaps
- Stability/maturity of transcribe.cpp, CrispASR and audio.cpp was not assessed (GitHub API was rate-limited). ONNX routes exist for Cohere on HF but were not examined.

## B. Memory, speed and maximum clip length

### Takeaway
Cohere and QwenCleo fit an 8 GB GPU; Jais needs ~12.4 GB in bf16 (16 GB card) or ~5 GB quantized. CPU faster-than-real-time is demonstrated for Cohere and Qwen3-ASR with C++ runtimes, not for Jais. Always pre-segment to ≤30 s.

### Cited Findings
**Memory**
- QwenCleo: PyTorch ~4.4 GB VRAM; audio.cpp Q8_0 ~3.4 GB, F16 ~5.0 GB (GTX 1660 Ti Laptop 6 GB) — [GGUF card](https://huggingface.co/mohammedaly22/QwenCleo-ASR-GGUF)
- Qwen3-ASR-1.7B CPU in PyTorch fp32: 11.26 GB peak RAM — [Big Iron](https://www.bigiron.cc/guides/qwen3-asr-vs-whisper-on-a-homelab-measured)
- Jais GPU peak: BF16 12.42 GiB; Q4_K_M+Q6_K encoder 5.03; Q8_0+F16 7.55; WER on Arabic leaderboard 22.85 → 22.99 → 22.83 (llama.cpp, `code_switch=False`, so not a code-switch test) — [GGUF card](https://huggingface.co/IFM/Jais-ASR-GGUF)
- Cohere CPU (transcribe.cpp): BF16/F16 are promoted to F32, ~13 GB peak RSS; use Q8_0 (2.35–2.65 GB) or Q4_K_M — [model page](https://github.com/handy-computer/transcribe.cpp/blob/main/docs/models/cohere-transcribe-2.0.md)
- Cohere (CrispASR, Apple M5 Pro Metal) peak RSS: F16 4.4 GB, Q8_0 2.5, Q5_K 1.8 — [card](https://huggingface.co/cstr/cohere-transcribe-2.0-GGUF)

**Speed (RTF = time ÷ audio; "n× real time" = 1/RTF)**
| Model / runtime | Hardware | Figure | Source |
|---|---|---|---|
| Cohere 2.0, transcribe.cpp Q8_0, CPU | Ryzen 7 PRO 4750U (laptop, 8 cores) | 5.58× (11 s), 4.59× (35 s) → RTF 0.18–0.22 | [model page](https://github.com/handy-computer/transcribe.cpp/blob/main/docs/models/cohere-transcribe-2.0.md) |
| same, Vulkan iGPU | same | 9.67× / 9.15× | same |
| same, CPU 4 threads | Apple M1 | 7.27× / 6.60× | same |
| Cohere 2.0, CrispASR Q8_0 / Q5_K, CPU 4 threads | shared 4-core VPS under load | 1.0× / 1.3× → RTF 0.75–1.0 | [card](https://huggingface.co/cstr/cohere-transcribe-2.0-GGUF) |
| Cohere 2.0, vLLM | H100 80 GB, 128 concurrent long files | 4,310× (3,969× with word times); vendor | [card](https://huggingface.co/CohereLabs/cohere-transcribe-2.0) |
| Qwen3-ASR-1.7B (base), transcribe.cpp Q8_0, CPU | Ryzen 7 4750U | 2.68× (11 s), 2.26× (35 s) → RTF 0.37–0.44 | [model page](https://github.com/handy-computer/transcribe.cpp/blob/main/docs/models/qwen3-asr-1.7b.md) |
| same, CPU | Apple M4 Max | 8.8–10.4× | same |
| Qwen3-ASR-1.7B, qwen-asr PyTorch fp32, CPU | i7-10700, 8 threads | RTF 1.48 | [Big Iron](https://www.bigiron.cc/guides/qwen3-asr-vs-whisper-on-a-homelab-measured) |
| QwenCleo, PyTorch bf16 / audio.cpp Q8_0 | GTX 1660 Ti Laptop, 16 short clips | RTF 0.557 / 0.177 (0.143 MMQ build) | [GGUF card](https://huggingface.co/mohammedaly22/QwenCleo-ASR-GGUF) |
| Qwen3-ASR-1.7B custom C++/CUDA engine (+aligner) | GTX 1660 Ti Max-Q | RTF 0.017 text, 0.02–0.032 with words (derived) | [third-party repo](https://github.com/ricky9w/qwen3-asr-engine) |
| Jais-ASR | — | no published CPU or GPU real-time factor found | — |

**Maximum clip length**
- `qwen-asr` splits at low-energy points at 1200 s for ASR and 180 s when timestamps are requested — [utils.py#L34-L36](https://github.com/QwenLM/Qwen3-ASR/blob/7c6daf77a2421100f5fb066495372c00129d39ff/qwen_asr/inference/utils.py#L34-L36), [qwen3_asr.py#L366](https://github.com/QwenLM/Qwen3-ASR/blob/7c6daf77a2421100f5fb066495372c00129d39ff/qwen_asr/inference/qwen3_asr.py#L366). Output is capped by `max_new_tokens`: 512 by default in `from_pretrained`, **256** in the `qwencleo-asr` wrapper — [qwen3_asr.py#L182](https://github.com/QwenLM/Qwen3-ASR/blob/7c6daf77a2421100f5fb066495372c00129d39ff/qwen_asr/inference/qwen3_asr.py#L182), [model.py](https://github.com/MohammedAly22/qwencleo-asr/blob/a3d37e4596ab048d1469222feeef3af9876f3674/src/qwencleo_asr/model.py)
- audio.cpp chunks long recordings automatically — [GGUF card](https://huggingface.co/mohammedaly22/QwenCleo-ASR-GGUF)
- Jais processor has no length limit, but the vLLM transcription endpoint splits at 30 s because "the model drops text on long segments": Earnings22 WER 44% with 157 s windows vs 13% with 30 s. Chat requests are not chunked — [plugin README](https://huggingface.co/IFM/Jais-ASR/blob/main/vllm_plugin/README.md). Transformers reports `truncated=True` if `max_new_tokens` is too small — [card](https://huggingface.co/IFM/Jais-ASR)
- Cohere: audio over 35 s is split automatically at quiet points (transformers, CrispASR, transcribe.cpp); no length limit; transcribe.cpp caps each piece at 512 tokens — [card](https://huggingface.co/CohereLabs/cohere-transcribe-2.0), [model page](https://github.com/handy-computer/transcribe.cpp/blob/main/docs/models/cohere-transcribe-2.0.md)

### Inferences
- With QwenCleo, passing a whole meeting through the wrapper would silently truncate (up to 1200 s of audio against 256 output tokens). Segment with VAD to ≤30 s and set `max_new_tokens` ≥ 448.
- Planning estimates (ESTIMATE, not measured): 1 h meeting on an 8-core CPU: Cohere Q8_0 about 12–20 min (laptop RTF 0.18–0.22 allowing for slower vCPUs ~0.33); QwenCleo Q8_0 about 22–35 min (0.37–0.44 up to ~0.6). On an 8–16 GB NVIDIA GPU both should be a few minutes or less; no measurement on such a card for Cohere.

### Gaps
- No server-vCPU benchmark for any of the three. No measured Cohere figure on T4/3060-class NVIDIA cards. No Jais speed at all. The two Cohere CPU results differ about fivefold (runtime, core count, load), so benchmark the target box.

## C. Timestamps and forced alignment

### Takeaway
Cohere times its own words and can align other models' text (Arabic timing accuracy unevaluated). Qwen3-ForcedAligner does **not** list Arabic. For Jais and QwenCleo the safe baseline is VAD segment times.

### Cited Findings
- Qwen3-ForcedAligner-0.6B exists, Apache-2.0, 1.84 GB ([HF](https://huggingface.co/Qwen/Qwen3-ForcedAligner-0.6B)); up to 5 min of speech in **11 languages: Chinese, English, Cantonese, French, German, Italian, Japanese, Korean, Portuguese, Russian, Spanish — no Arabic** — [technical report](https://arxiv.org/html/2601.21337v1), [repo](https://github.com/QwenLM/Qwen3-ASR)
- Its tokenizer for other languages just splits on whitespace and keeps Unicode letters/numbers, so Arabic text will run without error — [qwen3_forced_aligner.py](https://github.com/QwenLM/Qwen3-ASR/blob/7c6daf77a2421100f5fb066495372c00129d39ff/qwen_asr/inference/qwen3_forced_aligner.py)
- QwenCleo's GGUF card advertises word timestamps via that aligner — [card](https://huggingface.co/mohammedaly22/QwenCleo-ASR-GGUF). The transcribe.cpp packaging has none — [card](https://huggingface.co/reomar15/QwenCleo-ASR-transcribe-cpp-GGUF)
- Cohere 2.0: word timestamps at 10 ms (80 ms in vLLM), and forced alignment of a supplied transcript of any length via `get_alignment_logits` + `align_word_timestamps(language=...)`. **Timing was evaluated on English, French and Dutch only** — [card](https://huggingface.co/CohereLabs/cohere-transcribe-2.0)
- Jais documentation describes no timestamps — [card](https://huggingface.co/IFM/Jais-ASR)
- CrispASR external aligners (`-am`): `wav2vec2-aligner-ar` (jonatasgrosman), FastConformer-CTC `ar` (CC-BY-4.0), `qwen3-forced-aligner` ("more sensitive to leading silence than the CTC aligners") — [CLI docs](https://github.com/CrispStrobe/CrispASR/blob/main/docs/cli.md)
- MMS-300M forced aligner is CC-BY-NC-4.0 (non-commercial) — [card](https://huggingface.co/MahmoudAshraf/mms-300m-1130-forced-aligner)
- WhisperX `align()` with the Arabic wav2vec2 model: Latin words go through a wildcard (section 6)

### Inferences
- Order of preference for text-only models: (1) VAD segment start/end — free, robust, enough for click-to-play; (2) Cohere or wav2vec2-ar alignment if word highlighting is required, after checking ~20 code-switched clips by ear.
- WhisperX's `align()` accepts any list of `{start, end, text}` segments, so it can consume VAD segments from another model.

### Gaps
- No measured Arabic or Arabic-English word-boundary accuracy for any aligner here.

## D. Language setting and context/hotword prompts

### Takeaway
QwenCleo: force `Arabic`. Jais: `code_switch=True`, pin `ar` or `EG`. Cohere: test `ar` against auto (auto is reported better on code-switched clips ≥4 s). Only Qwen3-based models have a documented context prompt.

### Cited Findings
- QwenCleo: recommended hint `"Arabic"` (or `None`) — [card](https://huggingface.co/mohammedaly22/QwenCleo-ASR); quantized packages "are less reliable at automatic language detection", pass `--language Arabic` — [GGUF card](https://huggingface.co/mohammedaly22/QwenCleo-ASR-GGUF)
- In code, a forced language appends `language Arabic<asr_text>` to the prompt (text-only output); `context` is placed verbatim in the system message — [qwen3_asr.py#L448-L466](https://github.com/QwenLM/Qwen3-ASR/blob/7c6daf77a2421100f5fb066495372c00129d39ff/qwen_asr/inference/qwen3_asr.py#L448-L466)
- The report says the model uses system-prompt context as background knowledge but reports **no hotword/context evaluation** — [report](https://arxiv.org/html/2601.21337v1). The `qwencleo-asr` wrapper's `transcribe()` does not expose `context` — [model.py](https://github.com/MohammedAly22/qwencleo-asr/blob/a3d37e4596ab048d1469222feeef3af9876f3674/src/qwencleo_asr/model.py)
- Context in C++ runtimes: CrispASR `--context` / server `context` (Whisper-style `prompt` does not set it) — [CLI](https://github.com/CrispStrobe/CrispASR/blob/main/docs/cli.md), [server](https://github.com/CrispStrobe/CrispASR/blob/main/docs/server.md); transcribe.cpp `--vocabulary` and `--prompt` — [model page](https://github.com/handy-computer/transcribe.cpp/blob/main/docs/models/qwen3-asr-1.7b.md)
- Jais: `code_switch=True` keeps English/French/Spanish/Italian spans in their own script; it is a chat-template flag that puts `[Code-switch]` in the system message; an explicit system message overrides the flags; `language` is a generation-time constraint (`ar`, `msa`, `EG`, …) — [card](https://huggingface.co/IFM/Jais-ASR), [chat_template.jinja](https://huggingface.co/IFM/Jais-ASR/blob/main/chat_template.jinja)
- Jais vLLM transcription endpoint uses the request's `prompt` as the system message — [vllm_model.py](https://huggingface.co/IFM/Jais-ASR/blob/main/vllm_plugin/jais_asr_vllm/vllm_model.py)
- Jais offers no documented hotword/vocabulary feature — [card](https://huggingface.co/IFM/Jais-ASR)
- Cohere: `language="ar"` or `None` (no language label returned). On clips ≥4 s auto matches explicit and "can help on code-switched or dialectal speech" (up to 5.83 pp lower WER on SwitchLingua Arabic-English); under 4 s pass the language. **"Free-form text prompts and custom vocabulary lists are not supported."** — [card](https://huggingface.co/CohereLabs/cohere-transcribe-2.0)

### Inferences
- For Jais over HTTP, sending `prompt=[Code-switch]` should enable code-switch mode (derived from the two source files; UNTESTED). For `llama-server`, a system message on the chat endpoint would be the equivalent; also untested.
- Names/technical terms: with Cohere (or Jais) handle by post-processing against a glossary (fuzzy match, keep original text); with Qwen3-based models pass the meeting's attendee and product names as `context` and A/B it, since over-biasing is possible and unmeasured.

### Gaps
- Whether CrispASR exposes Jais `code_switch` was not verified. No measured effect of context biasing for any of the three.

## E. VAD and diarization for text-only output

### Takeaway
Segment first, transcribe each segment, and keep the segment's own times. Speakers come from running diarization on the audio separately and either cutting by speaker turns or matching by overlap.

### Cited Findings
- faster-whisper's bundled Silero v6 is usable standalone: `get_speech_timestamps()` returns sample indices, with `max_speech_duration_s` and `min_silence_duration_ms` — [vad.py#L51](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/vad.py#L51)
- Cohere 2.0 has no diarization — [card](https://huggingface.co/CohereLabs/cohere-transcribe-2.0)
- Don't put VAD before Cohere 2.0: in a 5,010-clip European-language test (no Arabic) Silero raised WER 4.98→5.23% and halved long-file speed — [CrispASR card](https://huggingface.co/cstr/cohere-transcribe-2.0-GGUF)
- CrispASR has built-in diarization (`foxnose`, Nemotron-3 `sortformer`, `pyannote`) and a `diarized_json` server format — [README](https://github.com/CrispStrobe/CrispASR)

### Inferences
- Text-only models (QwenCleo, Jais): diarize → merge same-speaker turns → split at silences into ~4–30 s pieces → transcribe each. This gives speaker + times with no aligner. Overlapping speech goes to one speaker.
- Without diarization: VAD with max 30 s; merge very short pieces so language handling has ≥4 s.
- Cohere: transcribe the whole file natively, then assign each word to the diarization turn with the largest time overlap.

## F. Pipeline 1: NVIDIA GPU, 8–16 GB

### Takeaway
Default to Cohere 2.0 in one process (native word times, ~4.3 GB weights). Swap in QwenCleo if it wins your accuracy A/B or you need the context prompt. Run diarization after ASR, not concurrently, on 8 GB.

### Cited Findings
- API calls follow the [Cohere card](https://huggingface.co/CohereLabs/cohere-transcribe-2.0), [qwen-asr source](https://github.com/QwenLM/Qwen3-ASR/blob/7c6daf77a2421100f5fb066495372c00129d39ff/qwen_asr/inference/qwen3_asr.py) and [faster-whisper VAD](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/vad.py#L51)

### Inferences
UNTESTED skeleton. 1a (Cohere; `pip install "transformers[torch,audio]>=5.27.0"`):
```python
import torch
from transformers import AutoModelForSpeechSeq2Seq, AutoProcessor

mid = "CohereLabs/cohere-transcribe-2.0"
proc = AutoProcessor.from_pretrained(mid)
model = AutoModelForSpeechSeq2Seq.from_pretrained(mid, device_map="auto", dtype=torch.bfloat16)

inp = proc.apply_transcription_request("meeting.wav", language="ar")  # A/B with language=None
inp = inp.to(model.device, dtype=model.dtype)
# generate() takes all 35 s chunks as one batch; feed long meetings in ~5-10 min pieces to bound VRAM
out = model.generate(**inp, return_alignment_logits=True, max_new_tokens=448)
texts = proc.decode(out.sequences, skip_special_tokens=True)
words = proc.align_word_timestamps(
    texts,
    out.alignment_logits,
    inp["attention_mask"],
    language="ar",
    audio_chunk_index=inp["audio_chunk_index"],
)
```
1b (QwenCleo; `pip install qwen-asr faster-whisper` in a separate environment):
```python
import torch
from qwen_asr import Qwen3ASRModel
from faster_whisper.audio import decode_audio
from faster_whisper.vad import get_speech_timestamps, VadOptions

audio = decode_audio("meeting.m4a", sampling_rate=16000)
spans = get_speech_timestamps(
    audio, VadOptions(max_speech_duration_s=30, min_silence_duration_ms=500)
)
model = Qwen3ASRModel.from_pretrained(
    "mohammedaly22/QwenCleo-ASR",
    dtype=torch.bfloat16,
    device_map="cuda:0",
    max_inference_batch_size=8,
    max_new_tokens=448,
)
res = model.transcribe(
    audio=[(audio[s["start"] : s["end"]], 16000) for s in spans], language="Arabic", context=""
)  # context = names, product terms
segments = [(s["start"] / 16000, s["end"] / 16000, r.text) for s, r in zip(spans, res)]
```
- On a T4 use `dtype=torch.float16` and the transformers backend (no bfloat16 or FlashInfer support on that generation); QwenCleo's GGUF author measured fp16 as slower than bf16 on a GTX 1660 Ti.
- Higher throughput later: `vllm serve` (Cohere `-vllm` repo, or Qwen3-ASR) behind the same queue.
- Jais variant: needs a 16 GB card in bf16 (12.4 GiB peak) or the AWQ/GGUF quantizations on 8 GB; feed ≤30 s VAD spans with `code_switch=True`.
- Then: pyannote community-1 → overlap assignment (section 5).

## G. Pipeline 2: CPU-only server

### Takeaway
transcribe.cpp with Cohere 2.0 Q8_0 is the best-evidenced choice (faster than real time on a laptop CPU, word times included). QwenCleo Q8_0 is the alternative at roughly half that speed with no word times. Jais on CPU is unmeasured; avoid for a 48 h build.

### Cited Findings
- Commands follow the [Cohere transcribe.cpp card](https://huggingface.co/handy-computer/cohere-transcribe-2.0-gguf) and [QwenCleo transcribe.cpp card](https://huggingface.co/reomar15/QwenCleo-ASR-transcribe-cpp-GGUF)

### Inferences
UNTESTED:
```bash
git clone https://github.com/handy-computer/transcribe.cpp && cd transcribe.cpp
cmake -B build && cmake --build build -j
ffmpeg -i meeting.m4a -ar 16000 -ac 1 meeting.wav

# 2a Cohere: whole file, internal 35 s chunking, word timestamps
build/bin/transcribe-cli -m cohere-transcribe-2.0-Q8_0.gguf -l ar --timestamps word meeting.wav

# 2b QwenCleo: cut with Silero VAD into <=30 s files first (snippet in F), then per piece
build/bin/transcribe-cli -m QwenCleo-ASR-1.7B-Q8_0.gguf --language ar piece_0001.wav
```
- Run one job at a time using all physical cores; keep the model loaded (server or library binding) rather than reloading per piece.
- Alternative for 2b with a ready HTTP server: audio.cpp with the author's own GGUF (`--language Arabic`), which also chunks long files itself.
- Diarization: sherpa-onnx (section 5); budget extra time on the order of RTF 0.1–0.3 per thread.
- Verify first: that the chosen quantization keeps code-switching accuracy on your own clips. Published quantization checks are mostly English/European or a 16-clip sample.

### Gaps
- transcribe.cpp's long-audio behaviour for Qwen3-ASR was not confirmed (hence the explicit VAD cut). No accuracy measurement exists for the third-party QwenCleo transcribe.cpp or llama.cpp conversions.

---

# Earlier findings: faster-whisper / Whisper (fallback and shared components)

## 1. Runtimes: which one, and the assembled pipeline

### Takeaway
Use **faster-whisper (CTranslate2)** as a Python library behind your own job queue; its `BatchedInferencePipeline` is the fastest simple GPU path. whisper.cpp is the alternative for CPU-only or phone. WhisperX does **not** do per-chunk language detection, which matters for code-switching.

### Cited Findings

**Runtime status**
| Runtime | Licence | Latest release | Notes |
|---|---|---|---|
| faster-whisper | MIT | v1.2.1, 2025-10-31 (repo pushed 2026-12-21) — [API](https://api.github.com/repos/SYSTRAN/faster-whisper/releases/latest), [repo](https://github.com/SYSTRAN/faster-whisper) | Sequential + batched; Silero v6 VAD bundled ([vad.py#L333](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/vad.py#L333)) |
| CTranslate2 | MIT | 4.9.5, "24 Dec" (page omits year; repo pushed 2026-12-29) — [releases](https://github.com/OpenNMT/CTranslate2/releases) | 4.9.4 added faster Whisper timestamp rules on CPU/CUDA |
| whisper.cpp | MIT | v1.9.6, 2026-11-23 — [API](https://api.github.com/repos/ggml-org/whisper.cpp/releases/latest) | Server, Silero VAD (`--vad`), iOS and Android examples ([README](https://github.com/ggml-org/whisper.cpp)) |
| WhisperX | BSD-2-Clause | v3.8.6 marked latest, 3.8.7rc1 pre-release; year not shown — [releases](https://github.com/m-bain/whisperX/releases) (repo pushed 2026-12-24) | faster-whisper + VAD + wav2vec2 alignment + pyannote; pins `torch~=2.8.0`, `pyannote-audio>=4.0.0,<4.2` ([pyproject](https://github.com/m-bain/whisperX/blob/46a4714dd56f39ff83c037dd63680abfcd287178/pyproject.toml)) |
| transformers | Apache-2.0 | v5.27.1, 2026-12-11 — [API](https://api.github.com/repos/huggingface/transformers/releases/latest) | Sequential (default) or chunked long-form; sequential "up to 0.5% WER more accurate" ([turbo model card](https://huggingface.co/openai/whisper-large-v3-turbo)) |
| speaches | MIT | tag v0.9.0-rc.3, 2025-12-27 (repo pushed 2026-12-30) — [API](https://api.github.com/repos/speaches-ai/speaches/releases/latest) | OpenAI-compatible server on faster-whisper ([README](https://github.com/speaches-ai/speaches)) |
| vLLM | Apache-2.0 | v0.36.0, 2026-12-25 — [API](https://api.github.com/repos/vllm-project/vllm/releases/latest) | `/v1/audio/transcriptions`; 25 MB default upload cap; beam search "highly inefficient"; `verbose_json` gives segment times only in the documented Whisper features ([docs](https://docs.vllm.ai/en/latest/serving/online_serving/speech_to_text.html)) |

**Memory by quantization / batching**
- large-v2, RTX 3070 Ti 8GB, 13 min audio, beam 5: fp16 1m03s / 4525 MB; int8 59s / 2926 MB; batch 8 fp16 17s / 6090 MB; batch 8 int8 16s / 4500 MB. openai/whisper 2m23s; whisper.cpp 1m05s; transformers 1m52s — [faster-whisper README](https://github.com/SYSTRAN/faster-whisper#benchmark)
- large-v3-turbo (GPU not named): fp16 19.155s / 2537 MB; int8 19.591s / 1545 MB; large-v3 fp16 52.0s / 4521 MB — [issue #1030](https://github.com/SYSTRAN/faster-whisper/issues/1030) (marked WIP; audio described as 13 min but WER column is from LibriSpeech)
- whisper.cpp peak VRAM on RTX 4090: large-v3 F16 4,426 MiB; turbo F16 2,324; turbo q8_0 1,594; turbo q5_0 1,308 — [computingforgeeks benchmark](https://computingforgeeks.com/whisper-cpp-linux-cuda/)

**Batched vs sequential are not equivalent (source read)**
- Batched hard-codes `condition_on_previous_text=False`, uses only the first temperature (no fallback) and sets `hallucination_silence_threshold=None` — [transcribe.py#L518-L555](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/transcribe.py#L518-L555)
- The batched generator never applies `no_speech_threshold`, `compression_ratio_threshold` or `log_prob_threshold`; it only reports the values — [#L118-L250](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/transcribe.py#L118-L250), [#L580-L622](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/transcribe.py#L580-L622)
- Batched defaults: `vad_filter=True`, `without_timestamps=True`, `batch_size=8` — [#L253-L297](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/transcribe.py#L253-L297). Sequential defaults: `vad_filter=False`, `condition_on_previous_text=True` — [#L779-L822](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/transcribe.py#L779-L822)
- WhisperX detects language once from the first 30 s (or uses the fixed one). Its `generate_segment_batched` uses one tokenizer for all chunks and never calls per-chunk detection, even though its options set `multilingual` — [asr.py#L39-L135](https://github.com/m-bain/whisperX/blob/46a4714dd56f39ff83c037dd63680abfcd287178/whisperx/asr.py#L39-L135), [#L456-L468](https://github.com/m-bain/whisperX/blob/46a4714dd56f39ff83c037dd63680abfcd287178/whisperx/asr.py#L456-L468)

**Recommended pipeline (assembled from source reading; NOT executed or tested)**

```
upload -> job queue -> faster-whisper (decodes/resamples to 16 kHz mono itself)
       -> VAD + batched ASR with word timestamps
       -> flag bad chunks (compression_ratio > 2.4 or avg_logprob < -1.0) -> re-run those sequentially
       -> (optional) diarization -> assign speaker to each word by time overlap
       -> store segments/words with confidence
```

```python
# pip install faster-whisper   (GPU also needs the NVIDIA CUDA libraries listed in the README)
from faster_whisper import WhisperModel, BatchedInferencePipeline

GPU = True
model = WhisperModel(
    "turbo",  # or the CT2 conversion of the model the accuracy research picks
    device="cuda" if GPU else "cpu",
    compute_type="int8_float16" if GPU else "int8",
    cpu_threads=0 if GPU else 8,
)  # set to physical core count
pipe = BatchedInferencePipeline(model=model)
segments, info = pipe.transcribe(
    "meeting.m4a",
    language="ar",
    multilingual=False,  # A/B test against multilingual=True (section 2)
    task="transcribe",
    beam_size=5,
    batch_size=8 if GPU else 4,  # lower if out of memory
    vad_filter=True,
    without_timestamps=False,
    word_timestamps=True,
    initial_prompt=None,  # A/B test a short mixed-script glossary
)
segments = list(segments)  # generator: work happens here
```

Fallback pass for flagged spans (sequential): `model.transcribe(path, clip_timestamps=[start, end], language="ar", condition_on_previous_text=False, temperature=[0.0,0.2,0.4,0.6,0.8,1.0])`.

CPU-only alternative: whisper.cpp `large-v3-turbo` **q8_0** with `--vad -l ar`, the fastest CPU configuration in the measured test in section 3 (avoid q5_0 on CPU).

### Inferences
- A library call in a worker process is faster to build in 48 h than operating vLLM, and keeps word timestamps and all decoding controls. speaches is reasonable if an OpenAI-style HTTP API is wanted.
- transformers adds nothing needed here unless the chosen model is a fine-tune/LoRA not yet converted; convert with CTranslate2's converter in that case.
- The "re-run flagged chunks sequentially" step restores the fallback that batched mode drops. It is a design proposal with no measured benefit.

### Gaps
- No controlled faster-whisper vs vLLM throughput comparison on identical hardware was found. A Hugging Face blog claims "nearly 8x" RTFx improvement for its vLLM-based endpoint over its previous endpoint on an L4; that is not a comparison with faster-whisper ([blog](https://huggingface.co/blog/fast-whisper-endpoints)).
- speaches batching and language options are not documented on its README page.

## 2. Language handling and decoding settings

### Takeaway
No setting makes stock Whisper reliably code-switch: published WER on Arabic–English / Egyptian code-switched speech with stock Whisper is very high, and English words tend to be transliterated, translated or dropped. Start with `language="ar"` and A/B test `multilingual=True` on your own audio; if you use it sequentially, set `condition_on_previous_text=False` (open bug).

### Cited Findings

**What each parameter does (faster-whisper commit 6195942)** — base URL `https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/transcribe.py`
| Parameter | Behaviour in code | Lines |
|---|---|---|
| `language=None` | One detection for the whole file, then fixed (unless `multilingual`). Batched runs it on the concatenated VAD chunks | [#L956-L996](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/transcribe.py#L956-L996), [#L469-L505](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/transcribe.py#L469-L505) |
| `language="ar"` | Skips detection; puts the `<\|ar\|>` token in the prompt; reports probability 1 | same |
| `multilingual=True` | Detects per 30 s window (sequential) or per chunk (batched) and **overwrites** the language token, so `language="ar"` no longer constrains it. Top language is applied with no confidence threshold | [#L1227-L1233](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/transcribe.py#L1227-L1233), [#L211-L218](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/transcribe.py#L211-L218) |
| `language_detection_segments` / `_threshold` (1 / 0.5) | Checks up to N 30 s windows; stops at the first whose top probability exceeds the threshold, else majority vote. Affects only the initial whole-file detection | [#L1809-L1885](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/transcribe.py#L1809-L1885) |
| `task="transcribe"` | Sets the task token in the tokenizer (vs `translate`) | [#L998](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/transcribe.py#L998) |
| `initial_prompt` | Sequential: seeds the history; with `condition_on_previous_text=False` it affects only the first window, with True it persists until it falls out of the last ~223 tokens. Batched: added to **every** chunk | [#L1178-L1184](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/transcribe.py#L1178-L1184), [#L1406-L1418](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/transcribe.py#L1406-L1418), [#L181-L190](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/transcribe.py#L181-L190) |
| `hotwords` | Inserted in the previous-text slot of every window (truncated to under half of max length); ignored if `prefix` is set | [#L1567-L1600](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/transcribe.py#L1567-L1600) |
| `condition_on_previous_text` | Sequential only: feeds prior output into the next window; prompt reset when temperature > `prompt_reset_on_temperature` (0.5) | [#L1406-L1418](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/transcribe.py#L1406-L1418) |
| `beam_size` (5) | Beam search at temperature 0 only; at temperature > 0 it samples with beam 1 and `best_of` hypotheses | [#L1465-L1479](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/transcribe.py#L1465-L1479) |
| `temperature` list | Sequential retries when compression ratio > 2.4 or avg logprob < −1.0; if all fail keeps the best logprob. Batched uses only the first | [#L1437-L1565](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/transcribe.py#L1437-L1565) |
| `no_speech_threshold` (0.6) | Sequential: skips the window if no-speech prob > threshold **and** avg logprob is not above `log_prob_threshold` | [#L1250-L1270](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/transcribe.py#L1250-L1270) |
| `vad_filter` | Sequential: cuts non-speech, concatenates the rest into one stream, restores timestamps; defaults (min silence 2000 ms, pad 400 ms). Batched: splits into chunks ≤30 s with min silence 160 ms | [#L920-L945](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/transcribe.py#L920-L945), [#L397-L412](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/transcribe.py#L397-L412), [vad.py#L14-L50](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/vad.py#L14-L50) |

**Per-window detection vs fixed Arabic**
- Open bug #1476 (opened 16 Aug 2026): with `multilingual=True` and default `condition_on_previous_text=True`, a window detected as English with p=1.0 is still decoded in the previous window's language because the old text stays in the prompt. Workaround: `condition_on_previous_text=False`. Fix PRs #1477 and #1746 open, unmerged. Users report sentences still dropping near switches with the fix — [issue #1476](https://github.com/SYSTRAN/faster-whisper/issues/1476)
- Casablanca paper, Whisper large-v3 on pooled code-switched segments (mostly Moroccan/Algerian with French; Egypt 72 and Jordan 52 segments with English): WER/CER auto 90.89/56.72; forced `ar` 103.57/67.58; forced `en` 131.54/108.07. Authors: Whisper "failed to produce any code-switched words in all scenarios"; with `en` it translated despite task=transcribe; with auto/`ar` it output transliterations — [arXiv 2410.04527](https://arxiv.org/html/2410.04527v1)
- Stock large-v3-turbo on ArzEn (Egyptian–English): WER 60.32%, PIER 62.73%; standard fine-tuning cut PIER to 19.55%. The paper does not state the language-token setting — [arXiv 2510.18724](https://arxiv.org/html/2510.18724v1)
- A wrong-language transcription report was resolved for one user by forcing `language` — [issue #869](https://github.com/SYSTRAN/faster-whisper/issues/869) (seen in search results only; UNVERIFIED)

**Two-stage pipelines (ASR then LLM correction)**
- Gemini 2.5 Flash correcting its own drafts: text-only correction "breaks 13–32% of already-correct transcripts"; with audio 1–3% (not Arabic-specific; open-weight Voxtral, which rarely edits, did not show the pattern) — [arXiv 2610.30385](https://arxiv.org/abs/2610.30385)
- Adjacent evidence for rescoring (not post-correction): an LLM-data-augmented language model rescoring Whisper N-best on Arabic–English code-switching gave about 5.5% relative WER improvement (e.g. 47→43, 42→41) — [SynData4GenAI 2024](https://www.isca-archive.org/syndata4genai_2024/alharbi24_syndata4genai.pdf) (figures from search summary; PDF not opened — UNVERIFIED)
- Removing known hallucination phrases ("bag of hallucinations") after decoding reduced WER on audio with non-speech sounds — [arXiv 2501.11378](https://arxiv.org/abs/2501.11378)

### Inferences
- Failure modes differ: fixed `ar` tends to transliterate English into Arabic script (content kept, spelling lossy); an `en` decision on a mostly-Arabic window can translate (verbatim content lost). This is why `ar` is the safer default, even though "auto" scored better than `ar` in Casablanca (that was per-segment auto on short segments, not one file-level guess).
- `language=None` with `multilingual=False` is the worst choice for meetings: the first 30 s (often greetings, possibly English) fixes the language for the whole file.
- A separate language-ID model is unlikely to help: the unit of decoding is a ≤30 s chunk with one language token, while Egyptian–English switching happens inside sentences. The better lever is a code-switch fine-tuned model (other researcher's scope).
- For LLM use: keep the raw transcript as the source of truth; let the LLM work on it for summaries, not overwrite it. If correcting, restrict edits to low-confidence words and a domain glossary.

### Gaps
- No controlled study was found comparing `language="ar"` vs `multilingual=True` in faster-whisper on Egyptian–English. No measured effect of `initial_prompt`/`hotwords` on Arabic code-switching.
- No measured evidence for "second ASR model on low-confidence segments".

## 3. Speed: CPU and GPU real-time factors

### Takeaway
RTF = processing time / audio length (lower is faster). Turbo on a modern 8 vCPU server is about 0.25–0.43 (whisper.cpp, measured), on a 4090 about 0.017; a 4-core laptop is roughly real time or worse (estimate). No trustworthy faster-whisper + turbo **CPU** measurement was found.

### Cited Findings

**CPU (measured)**
| Hardware | Runtime / model | Audio | Time | RTF | Source |
|---|---|---|---|---|---|
| GCP c3-standard-8, 8 vCPU Xeon 8481C (AMX), 8 threads, beam 5 | whisper.cpp 1.9.6 turbo q8_0 | 600 s | 146.8 s | **0.245** | [computingforgeeks](https://computingforgeeks.com/whisper-cpp-linux-cuda/) |
| same | turbo F16 | 600 s | 256.4 s | 0.427 | same |
| same | turbo q5_0 | 600 s | 532.3 s | 0.887 | same |
| same | large-v3 q8_0 / F16 | 600 s | 324.4 / 474.5 s | 0.541 / 0.791 | same |
| i9-9980HK, 16 threads | whisper.cpp 1.9.6 turbo | 3,597.85 s | 1,978.6 s | **0.55** | [kextcache](https://kextcache.com/local-whisper-transcription-speed/) |
| EPYC 7V13, 4 / 8 threads | whisper.cpp turbo INT8 | one 20 s clip | 28.4 / 15.5 s | 1.42 / 0.78 (derived: time ÷ 20) | [arXiv 2607.21075](https://arxiv.org/html/2607.21075) |
| i7-12700K, 8 threads | faster-whisper **small** int8 (seq / batch 8) | 13 min | 1m42s / 51s | 0.13 / 0.065 (derived) | [README](https://github.com/SYSTRAN/faster-whisper#benchmark) |

**GPU (measured)**
| GPU | Runtime / model | Result | RTF | Source |
|---|---|---|---|---|
| RTX 4090 | whisper.cpp turbo F16 / large-v3 F16, beam 5 | 600 s in 9.90 / 23.37 s (turbo greedy 5.50 s) | **0.017** / 0.039 | [computingforgeeks](https://computingforgeeks.com/whisper-cpp-linux-cuda/) |
| T4 | faster-whisper float16, model not named in the table (repo default is turbo — UNVERIFIED), seq beam 5 / batch 8 beam 5 | 240 s in 6.34 / 3.86 s | **0.026 / 0.016** | [personal project](https://github.com/owlshul/gs-economy-transcriber) (single clip) |
| RTX 3070 Ti 8GB | faster-whisper large-v2 fp16, seq / batch 8 | 13 min in 63 / 17 s | 0.081 / 0.022 (derived) | [README](https://github.com/SYSTRAN/faster-whisper#benchmark) |
| RTX 3090 | transformers turbo, flash-attn 2 | 100 min in 2m59s | 0.030 (derived: 179/6000) | [HF discussion](https://huggingface.co/openai/whisper-large-v3-turbo/discussions/40) (informal) |
| RTX 3060 **Laptop** 6GB | faster-whisper turbo int8, seq / batch 10 | 39.0 / 11.5 s; **audio length not stated, no RTF** | — | [issue #1030 comment](https://github.com/SYSTRAN/faster-whisper/issues/1030#issuecomment-2389988069) |

### Inferences (ESTIMATES for planning; ASR only)
| Target | Turbo RTF estimate | 1 h meeting | Basis |
|---|---|---|---|
| 4-core laptop CPU | ~1.0 (range 0.7–1.5) | 40–90 min | EPYC 4 threads: 28.4 s for one 30 s decode window → 28.4/30 = 0.95. A 20 s clip is padded to 30 s, so dividing by 20 overstates; more speech per window adds decoder time. Laptop range is a judgement, not measured |
| 8 vCPU server | 0.25–0.55 | 15–33 min | measured 0.245 (AMX Xeon, q8_0) to 0.55 (older 8-core/16-thread i9) |
| 16 vCPU server | do not assume better than ~0.2 | ≥12 min | no measurement; EPYC data scales sub-linearly at low thread counts (4→8 threads: 28.4→15.5 s). Running 2 files × 8 threads likely beats 1 × 16 |
| T4 | 0.016–0.03 | 1–2 min | measured 4-min clip above |
| RTX 3060 desktop | ~0.03 sequential, lower batched | ~2 min | 3070 Ti large-v2 0.081 ÷ turbo speed-up (52.0/19.155 = 2.7, issue #1030) = 0.030; 3060 is slower than 3070 Ti, so allow 2–4 min |
| RTX 4090 | ~0.017 | ~1 min | measured |

- Add time for word alignment, re-runs and diarization (section 5). On CPU, diarization can cost as much as ASR.
- A CPU-only server can handle post-meeting batch transcription but not many concurrent live users: one 8 vCPU box at RTF 0.25–0.55 processes about 2–4 audio-hours per wall-clock hour.

### Gaps
- No measured faster-whisper + large-v3/turbo CPU figures; no measured desktop RTX 3060 or 16 vCPU figures. Run a 10-minute benchmark on the target machine first (under an hour of work).

## 4. Voice activity detection

### Takeaway
Use the Silero v6 VAD already bundled in faster-whisper (MIT, no extra integration). WebRTC VAD is clearly weaker; TEN VAD has a restrictive licence.

### Cited Findings
- Silero's own benchmark (17 h multi-domain): ROC-AUC WebRTC 0.73, v5 0.96, v6 0.97; speech accuracy 0.74 / 0.91 / 0.92; noise-only (ESC-50) accuracy 0 / 0.61 / 0.87 — [quality metrics wiki](https://github.com/snakers4/silero-vad/wiki/Quality-Metrics) (vendor-run)
- Silero is MIT; latest v6.3, 2026-11-23 — [API](https://api.github.com/repos/snakers4/silero-vad/releases/latest)
- faster-whisper ships `silero_vad_v6.onnx` — [vad.py#L333-L337](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/vad.py#L333-L337); whisper.cpp supports Silero via `--vad` — [README](https://github.com/ggml-org/whisper.cpp)
- TEN VAD: claims better precision and lower RTF than Silero (self-run; e.g. Xeon 6348 RTF 0.0086 vs 0.0127) — [repo](https://github.com/TEN-framework/ten-vad). Licence is Apache-2.0 **plus conditions**, including not deploying it "in a way that competes with Agora's offerings" — [LICENSE](https://github.com/TEN-framework/ten-vad/blob/main/LICENSE)
- py-webrtcvad: last push July 2024; licence not auto-identified by GitHub — [repo](https://github.com/wiseman/py-webrtcvad)
- WhisperX defaults to pyannote VAD, with Silero selectable (`vad_method`) — [asr.py](https://github.com/m-bain/whisperX/blob/46a4714dd56f39ff83c037dd63680abfcd287178/whisperx/asr.py#L479-L620)

### Inferences
- Defaults are a sound start. If quiet speakers are lost, lower `threshold` (0.5 → 0.35) via `vad_parameters`; this is tuning advice, not measured.
- Avoid TEN VAD for a product unless the licence is reviewed.

### Gaps
- No VAD benchmark on Arabic meeting audio found.

## 5. Speaker diarization

### Takeaway
Treat diarization as an optional second job, not part of the critical path. If included: **pyannote community-1** on GPU (best-documented quality, gated download), or **sherpa-onnx** for an ungated, CPU-friendly ONNX build.

### Cited Findings
- pyannote.audio 4.2.0 released 2026-12-03, code MIT — [API](https://api.github.com/repos/pyannote/pyannote-audio/releases/latest)
- `speaker-diarization-community-1`: CC-BY-4.0, free; requires accepting conditions, sharing contact info and a HF token; can then be cloned and loaded offline; CPU by default. DER: AMI-IHM 17.0, AMI-SDM 19.9, DIHARD3 20.2, VoxConverse 11.2 (3.1: 18.8, 22.7, 21.4, 11.2) — [model card](https://huggingface.co/pyannote/speaker-diarization-community-1)
- CPU speed: a competing library's author reports community-1 at RTF 0.86 on CPU (10 min → 8.6 min), CPU not named — [Show HN](https://news.ycombinator.com/item?id=47233487) (competitor claim, weak)
- pyannote 4.0.3 VRAM spike: >9.5 GB vs 2.59/1.59 GB for 3.3.2 on a 72-min file; `embedding_batch_size=4` cut peak to ~0.46 GiB in a commenter's test; issue labelled wontfix — [issue #1963](https://github.com/pyannote/pyannote-audio/issues/1963)
- sherpa-onnx (Apache-2.0): pyannote segmentation-3.0 ONNX + embedding model; single CPU thread RTF 0.11–0.12 (NeMo TitaNet) and 0.24–0.30 (3D-Speaker) on a ~57 s file, CPU not named; the Reverb segmentation model is non-commercial — [docs](https://k2-fsa.github.io/sherpa/onnx/speaker-diarization/models.html)
- NVIDIA Streaming Sortformer 4spk v2.1: NVIDIA Open Model License; max 4 speakers; AMI-IHM DER 15.9–16.67; RTF 0.002–0.093 on RTX 6000 Ada — [card](https://huggingface.co/nvidia/diar_streaming_sortformer_4spk-v2.1). Offline v1 is CC-BY-NC (non-commercial) — [card](https://huggingface.co/nvidia/diar_sortformer_4spk-v1) (from search summary)
- Nemotron 3 Diarization: OpenMDW 1.1, commercial use allowed, up to 8 speakers, RTFx 1340 (batch 1, 30.4 s latency) on RTX PRO 5000; designed for NVIDIA GPUs/Linux; no CPU statement — [card](https://huggingface.co/nvidia/Nemotron-3-Diarization)
- diart (MIT): last release v0.9.2, Feb 2025 — [API](https://api.github.com/repos/juanmc2005/diart/releases/latest). SpeechBrain (Apache-2.0): v1.1.2, Oct 2026 — [API](https://api.github.com/repos/speechbrain/speechbrain/releases/latest)

### Inferences
- Effort: pyannote via WhisperX's `DiarizationPipeline` is the shortest path (a few hours including token setup); plain pyannote plus your own max-overlap word assignment is similar. Sortformer adds the NeMo dependency stack; diart/SpeechBrain need more assembly.
- Pass a known participant count (or min/max) where the app has it.
- In a 48 h build, ship transcripts without speakers first; add diarization behind a flag.

### Gaps
- No reliable community-1 CPU benchmark with named hardware; no diarization accuracy figures for Arabic code-switched meetings; Sortformer/Nemotron CPU viability unknown (a C++/GGUF runtime is mentioned in NVIDIA cards but not verified).

## 6. Word-level timestamps for Arabic

### Takeaway
Use faster-whisper's built-in cross-attention word timestamps. Add WhisperX alignment only if timing proves inadequate: its Arabic aligner has no Latin letters or digits, so English words are aligned by a wildcard, not acoustically matched by character.

### Cited Findings
- WhisperX's default Arabic aligner is `jonatasgrosman/wav2vec2-large-xlsr-53-arabic` — [alignment.py#L71-L110](https://github.com/m-bain/whisperX/blob/46a4714dd56f39ff83c037dd63680abfcd287178/whisperx/alignment.py#L71-L110)
- Its 51-token vocabulary is Arabic letters, diacritics, `|`, `-` and specials; no Latin letters or digits — [vocab.json](https://huggingface.co/jonatasgrosman/wav2vec2-large-xlsr-53-arabic/raw/main/vocab.json)
- Apache-2.0; trained on Common Voice 6.1 and Arabic Speech Corpus; CV test WER 39.59%, CER 18.18% — [model card](https://huggingface.co/jonatasgrosman/wav2vec2-large-xlsr-53-arabic)
- Unknown characters (digits, symbols, foreign script) map to a wildcard column = max non-blank score per frame — [alignment.py#L313-L322](https://github.com/m-bain/whisperX/blob/46a4714dd56f39ff83c037dd63680abfcd287178/whisperx/alignment.py#L313-L322); words still lacking times are interpolated from neighbours — [alignment.py#L400-L420](https://github.com/m-bain/whisperX/blob/46a4714dd56f39ff83c037dd63680abfcd287178/whisperx/alignment.py#L400-L420)
- faster-whisper word timestamps come from the Whisper model itself (`add_word_timestamps`) — [transcribe.py#L1602](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/transcribe.py#L1602)
- One user found turbo (a particular CT2 conversion) dropped speech with `word_timestamps=True` on an English clip; others reproduced; `mobiuslabsgmbh` conversion or an `initial_prompt` avoided it — [issue #1030 comments](https://github.com/SYSTRAN/faster-whisper/issues/1030#issuecomment-2440084578)

### Inferences
- With a mixed-script transcript, long English spans under the wildcard will have coarse boundaries. For meeting search and click-to-play, segment/word precision from Whisper is enough.
- Use the model name faster-whisper maps to `"turbo"` rather than third-party conversions.

### Gaps
- No measured word-boundary error for Arabic or code-switched speech, for either method.

## 7. Audio preprocessing and long files

### Takeaway
Convert to 16 kHz mono and otherwise leave the audio alone; do not denoise by default. Let the library do the chunking.

### Cited Findings
- Speech enhancement (MetricGAN+) before ASR degraded results in all 40 tested configurations across four ASR systems including Whisper; semantic WER rose 1.1–46.6 points (medical English) — [arXiv 2512.17562](https://arxiv.org/abs/2512.17562)
- A second preprint found separation/denoising before zero-shot Whisper also hurt (Bengali and English) — [arXiv 2603.04710](https://arxiv.org/abs/2603.04710) (from search summary)
- pyannote community-1 expects mono 16 kHz and downmixes/resamples automatically — [card](https://huggingface.co/pyannote/speaker-diarization-community-1)
- Users report memory climbing to 26–27 GB and the process being killed on an 11-hour file (turbo and large-v3) — [issue #1030 comments](https://github.com/SYSTRAN/faster-whisper/issues/1030#issuecomment-2403305118) (2024)
- faster-whisper computes features for the whole (VAD-filtered) audio before the sequential loop — [transcribe.py#L947](https://github.com/SYSTRAN/faster-whisper/blob/619594221564e7928c830db85773aa407a047dcc/faster_whisper/transcribe.py#L947)

### Inferences
- Cap uploads or pre-split very long files (e.g. 30–60 min pieces cut at silences with ffmpeg), offsetting timestamps.
- Record close to the speakers; capture quality matters more than post-filtering.

### Gaps
- No solid evidence either way on loudness normalisation for Whisper.

## 8. On-device options for phones

### Takeaway
Keep transcription server-side for the 48 h build. On-device is practical only with small/quantized models, Arabic code-switch quality at those sizes is unestablished, and WhisperKit's Android SDK is a paid-tier (Pro SDK) feature.

### Cited Findings
- whisper.cpp memory/disk: tiny ~273 MB/75 MiB; base ~388 MB/142 MiB; small ~852 MB/466 MiB; medium ~2.1 GB/1.5 GiB; large ~3.9 GB/2.9 GiB. iOS (`whisper.objc`, `whisper.swiftui`) and Android (`whisper.android`) examples; MIT — [README](https://github.com/ggml-org/whisper.cpp)
- turbo q5_0 file is ~547 MiB — [kextcache](https://kextcache.com/local-whisper-transcription-speed/)
- WhisperKit is now in `argmax-oss-swift` (MIT, v1.2.0, 2026-12-18), with SpeakerKit (pyannote community-1) on iOS 16+; Android support is listed under Argmax **Pro** SDK; a turbo variant `large-v3-v20240930_626MB` exists — [repo](https://github.com/argmaxinc/argmax-oss-swift)
- sherpa-onnx (Apache-2.0) documents offline Whisper models via ONNX and is actively pushed — [docs](https://k2-fsa.github.io/sherpa/onnx/pretrained_models/whisper/index.html), [repo](https://github.com/k2-fsa/sherpa-onnx)

### Inferences
- If offline capture is needed, record on the phone and upload later; that needs no on-device model.
- whisper.cpp is the only option here covering both platforms from one free codebase with turbo-quantized support; turbo q5_0 might run on recent high-RAM phones but speed, heat and battery are untested.

### Gaps
- No phone benchmarks for turbo, and no Arabic (let alone Egyptian code-switch) quality figures for tiny/base/small/quantized turbo on-device. Turbo support in sherpa-onnx was not confirmed from the page opened.
