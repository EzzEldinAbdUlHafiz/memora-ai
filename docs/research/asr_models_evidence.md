# Open-weight ASR for spontaneous Egyptian Arabic with intra-sentential English (evidence as of 30 December 2026)

Notes on reading this file: every number carries the page it came from. "Self-reported" means the model's own author measured it. "Third party" means someone else measured it, although several "third parties" sell a competing system. Numbers from different datasets or normalizations are NOT comparable. No weights were downloaded or run.

## Q1. What WER/CER exists on Egyptian Arabic and Arabic-English code-switching?

### Takeaway
No independent benchmark compares the current open candidates on spontaneous Egyptian-English switching with each language kept in its own script. The evidence is split between self-reported Egyptian fine-tunes, vendor benchmarks on other code-switching sets, and one third-party Egyptian test that is not code-switching specific.

### Cited Findings

**A. Egyptian-English code-switching (ArzEn family)**
- ArzEn test, self-reported, beam 5, normalization not described: whisper-large-v3-turbo zero-shot 55.2% WER (English recall 19.0%); sabbora-whisper-small 25.5% (85.2%); sabbora-whisper-turbo LoRA 18.8% (89.7%); unpublished whisper-medium full fine-tune 18.9% (90.5%). Dev split (783 clips): 46.7 / 23.9 / 16.5 / 17.4. Test size not stated. — [sabbora-whisper-turbo card](https://huggingface.co/OxHazem/sabbora-whisper-turbo)
- ArzEn test (1,470 clips, 2.87 h), self-reported, normalization not stated: public large-v3-turbo zero-shot 61.31% overall, 64.24% code-switched WER; the author's private models reach 14.72/13.74 and 13.37/12.47 but are not released. — [actually-fahmak](https://github.com/AwkAmr/actually-fahmak)
- ArzEn, academic paper, normalization not described: off-the-shelf large-v3-turbo 60.32 WER (PIER 62.73); plain fine-tune 31.37; best weighted-loss variant 31.19. — [arXiv 2510.18724](https://arxiv.org/html/2510.18724v1)
- ArzEn-ST, ArzEn-LLM paper, no eval normalization or explicit ASR split stated: Whisper Small 32.6 WER / 12.8 CER, Whisper Medium 31.1 / 12.0; earlier baselines 57.9/36.2 and 34.7/20.0. — [arXiv 2406.18120](https://arxiv.org/html/2406.18120v1)

**B. Egyptian + code-switching, author's own test set (self-reported)**
- 3,699 utterances, "Egyptian-aware normalization", columns are WER all / WER Arabic-only / WER code-switched. — [QwenCleo-ASR card](https://huggingface.co/mohammedaly22/QwenCleo-ASR) ([raw README](https://huggingface.co/mohammedaly22/QwenCleo-ASR/raw/main/README.md))

| Model | All | AR | CS |
|---|---|---|---|
| QwenCleo-ASR | 19.85 | 19.08 | 20.75 |
| Arabic-Whisper-CodeSwitching (large-v2 fine-tune) | 37.98 | 38.48 | 36.92 |
| Nemotron-3.5 0.6B | 38.04 | 36.23 | 41.44 |
| Qwen3-ASR-1.7B base | 41.51 | 40.59 | 43.20 |
| Whisper large-v3-turbo (a fine-tune) | 50.83 | 48.37 | 55.08 |
| Cohere Transcribe 03-2026 | 53.20 | 47.95 | 63.76 |
| Whisper large-v3 | 63.94 | 49.25 | 59.32 |
| Whisper large-v2 | 72.34 | 60.75 | 66.85 |
| Whisper large-v3-turbo | 73.83 | 59.37 | 66.08 |

- **Red flag:** in the stock Whisper rows, "All" is higher than BOTH subsets (e.g. large-v3 63.94 vs 49.25 and 59.32). That should be impossible if "All" is the pooled union of the two subsets. The page's headline metadata CER (10.640) also differs from the table's 10.52. The test set's origin is not described. — same card

**C. Egyptian-English, commercial systems only (reference point)**
- Perle set, 300 Egyptian utterances; normalization: lowercase, punctuation removed, whitespace only (no hamza/ta-marbuta folding; Latin-vs-Arabic script differences count as errors): ElevenLabs Scribe v2 13.1% WER, Google Chirp 3 59.7%. No open model tested. Audio is NOT spontaneous: recruited speakers re-recorded transcripts with headset/USB mics. — [arXiv 2605.19069](https://arxiv.org/pdf/2605.19069)
- A developer's Qwen3-ASR-0.6B fine-tune scored on that set: base 59.83 WER / 37.53 CER; fine-tune 58.82 / 41.65 (punctuation and tashkeel removed, alef/ya/ta-marbuta unified). — [Eman-Fouda checkpoints](https://huggingface.co/Eman-Fouda/qwen3-asr-round1-checkpoints)

**D. Arabic-English code-switching, not Egyptian-specific**
- SwitchLingua Arabic-English pair, Cohere's own evaluation (Table 16), WER: cohere-transcribe-2.0 **21.02**; cohere-transcribe-03-2026 41.75; nano 42.45; Nemotron-3.5-Transcribe-30B 42.65; Musci-ASR 46.20; thewhisper-large-v3-turbo 47.36; Qwen3-ASR-1.7B 52.10; Voxtral-Small-24B 56.38; Whisper large-v3 72.11. APIs: MAI-Transcribe-2.5 10.93, ElevenLabs Scribe v3 14.95, OpenAI gpt-transcribe 19.50. Jais-ASR and cohere-arabic are not in the table. — [arXiv 2612.19230](https://arxiv.org/html/2612.19230v1)
- SwitchLingua audio is "over 80 hours ... from 174 speakers" built "based on the textual data", and the text comes from a multi-agent synthesis framework, so it is likely not spontaneous speech (inference). — [arXiv 2506.00087](https://arxiv.org/abs/2506.00087)
- IFM's internal benchmark (self-reported; diacritics stripped; **code-switched words accepted in either script**), WER/CER. Code-switched (n=1,072): Jais-ASR 35.4/17.4, ElevenLabs Scribe v2 37.1/18.0, Cohere-arabic 45.9/28.4, Audar 48.8/28.1. Heavy CS (n=209): Jais 40.5/22.6, Scribe v2 41.4/21.3, Cohere-arabic 54.0/37.1, Audar 57.5/37.5. — [IFM Jais-ASR blog](https://ifm.ai/blog/jais-asr/)
- Mixat (Emirati-English, 1,585 clips), same blog: Jais 17.8/6.0; Audar (their reported figure) 19.4/7.3; Cohere-arabic 25.7/15.0. — [blog](https://ifm.ai/blog/jais-asr/)
- Mixat test, separate author: large-v3-turbo 27.94 WER, Emirati fine-tune 20.22. — [mixat-emirati card](https://huggingface.co/KhaledAlMarri/whisper-large-v3-turbo-mixat-emirati) (seen via search summary only; page not opened: treat as UNVERIFIED)
- Casablanca, code-switching segments only (English AND French, all dialects pooled), Whisper large-v3 WER/CER: auto language 90.89/56.72; forced en 131.54/108.07; forced ar 103.57/67.58. — [Casablanca, arXiv 2410.04527, Table 6](https://arxiv.org/pdf/2410.04527)
- NADI 2026 code-switched subtask is **Tunisian** (with French/English), so only indirect: whisper-large-v3 baseline 88.60 WER; top teams 14.41 (fine-tuned Cohere Arabic), 14.49 (whisper-large-v3 LoRA). — [arXiv 2609.27086, Table D.1](https://arxiv.org/pdf/2609.27086)

**E. Egyptian Arabic, not code-switching specific**
- Sada-ASR paper private test, Egyptian subset (1,508 released clips of 3.37 h; full Egyptian 20.2 h); punctuation, diacritics removed, alef/hamza folded. The authors rank their own production recognizer first, but they are third party to the other systems. WER / CER: Sada-ASR 9.48/3.73; MAI-Transcribe-2 13.26/6.56; Gemini 3.5 14.32/7.31; Scribe v2 15.19/7.33; **Jais-ASR 16.55/6.67**; Speechmatics 17.56/8.17; gpt-transcribe 17.78/8.79; **Cohere Transcribe Arabic 25.33/15.52**; Audar 25.45/11.62; **Whisper large-v3 28.11/14.49**; FastConformer-Arabic 28.65/11.92; Nemotron-3.5 31.57/12.49. — [arXiv 2611.19512, Tables 3 and 7](https://arxiv.org/pdf/2611.19512)
- IFM internal Egyptian dialect table, WER/CER: Scribe v2 21.7/8.7; HUMAIN 22.5/10.2; Jais 22.9/9.3; Speechmatics 24.1/13.1; Nova-3 32.7/15.3; Audar 32.8/15.3; Cohere-arabic 33.2/20.5. — [blog](https://ifm.ai/blog/jais-asr/)
- Casablanca Egypt, raw → preprocessed WER/CER: whisper-large-v2 61.99/26.38 → 52.38/21.71; large-v3 59.11/24.77 → 48.95/19.86; SeamlessM4T-v2 61.82/29.83 → 49.75/24.47; MMS-1b 88.54/43.59 → 85.84/40.58. — [arXiv 2410.04527, Table 3](https://arxiv.org/pdf/2410.04527)
- IbrahimAmin whisper-small fine-tune (self-reported, BasicTextNormalizer), baseline → fine-tuned WER: FLEURS ar_eg 30.29→24.36; ESCWA 98.15→45.12; MGB-3 dev-test 72.67–79.84→44.29–49.00 (multi-reference WER); Common Voice 17 ar 74.16→69.14. — [model card](https://huggingface.co/IbrahimAmin/code-switched-egyptian-arabic-whisper-small)

**F. Open Universal Arabic ASR Leaderboard (six sets, mostly MSA/other dialects, little or no English)**
- Cohere's paper: cohere-transcribe-2.0 19.96 average WER, nano 22.29, Jais-ASR 22.82, cohere-arabic 24.19; Sirocco-ASR-v1 19.34 but non-commercial. — [arXiv 2612.19230](https://arxiv.org/html/2612.19230v1)
- Jais card: Jais 22.85 WER / 8.37 CER. — [Jais-ASR](https://huggingface.co/IFM/Jais-ASR). Cohere-arabic card (07.07.2026 scoring): 25.87 / 11.80 — [card](https://huggingface.co/CohereLabs/cohere-transcribe-arabic-07-2026). The leaderboard changed its scoring on 27 July 2026, so old and new rows differ ([Sada paper](https://arxiv.org/pdf/2611.19512)).

### Inferences
- Stock Whisper sits around 55–66% WER on Egyptian-English code-switched test sets across three independent authors (sections A, B), while several Egyptian/CS fine-tunes report about 19–37%. The direction is well supported even though the exact figures are not comparable.
- Cohere Transcribe 2.0's 21.02% on SwitchLingua ar-en cannot be read as Egyptian performance.

### Gaps
- No ArzEn result was found for Jais-ASR, Cohere (any), Voxtral, Omnilingual, SeamlessM4T, Canary/Parakeet or Qwen-Omni.
- No QASR code-switching number and no ArzEn-LLM large-v3 number was found. ArzEn/ArzEn-ST data licence terms were not checked.
- cohere-transcribe-2.0 has no published Egyptian-only figure in the text read.

## Q2. How do the candidate models compare (accuracy, licence, size, features, hardware)?

### Takeaway
Licence-clean, Arabic-capable candidates for this task are QwenCleo-ASR (Egyptian CS fine-tune), Jais-ASR (strongest third-party Egyptian figure among open weights found), and Cohere Transcribe 2.0 (timestamps and a documented CPU path). Parameter counts and file sizes below come from the Hugging Face API (`https://huggingface.co/api/models/<repo>` and `/tree/main`), queried 30 Dec 2026.

### Cited Findings

| Model (link) | Licence | Params / main weights | Word timestamps | Punctuation | Memory / CPU |
|---|---|---|---|---|---|
| [QwenCleo-ASR](https://huggingface.co/mohammedaly22/QwenCleo-ASR) | Apache-2.0, ungated | 2.04B / 4.08 GB | not documented | not documented | CPU not documented; vLLM streaming needs Ampere+ GPU |
| [Jais-ASR](https://huggingface.co/IFM/Jais-ASR) | Apache-2.0, ungated | 5.72B / 11.4 GB | not documented | not documented | ~12 GB GPU, bfloat16; CPU not addressed |
| [cohere-transcribe-2.0](https://huggingface.co/CohereLabs/cohere-transcribe-2.0) | Apache-2.0, ungated | 2.15B / 4.30 GB | **yes** (10 ms; evaluated only on en/fr/nl) | shown in examples, not specified | runs on CPU via transcribe.cpp / CrispASR GGUF |
| [cohere-transcribe-2.0-nano](https://huggingface.co/CohereLabs/cohere-transcribe-2.0-nano) | Apache-2.0 | 0.46B / 0.91 GB | yes | as above | CPU |
| [cohere-transcribe-arabic-07-2026](https://huggingface.co/CohereLabs/cohere-transcribe-arabic-07-2026) | Apache-2.0, auto-gated (share HF info) | 2.07B / 4.13 GB | **no** | not mentioned | not stated |
| [whisper-large-v2](https://huggingface.co/openai/whisper-large-v2) | Apache-2.0 (HF tag) | 1.54B / 6.17 GB (fp32 file) | yes via [faster-whisper](https://github.com/SYSTRAN/faster-whisper) | yes (not checked on a page) | GPU VRAM 4525 MB fp16, 2926 MB int8 |
| [whisper-large-v3](https://huggingface.co/openai/whisper-large-v3) | Apache-2.0 (HF tag) | 1.54B / 3.09 GB | as above | as above | similar to v2 (inference) |
| [whisper-large-v3-turbo](https://huggingface.co/openai/whisper-large-v3-turbo) | MIT | 0.81B / 1.62 GB | as above | as above | CPU 2.47 GB RAM ([test](https://computingforgeeks.com/cohere-transcribe-2-self-hosted/)) |
| [IbrahimAmin whisper-small CS](https://huggingface.co/IbrahimAmin/code-switched-egyptian-arabic-whisper-small) | Apache-2.0 | 0.24B / 0.97 GB | Whisper method | not stated | CPU-feasible (inference) |
| [Arabic-Whisper-CodeSwitching](https://huggingface.co/MohamedRashad/Arabic-Whisper-CodeSwitching-Edition) | **GPL-3.0** | 1.54B / 3.09 GB | Whisper method | not stated | large-class |
| [sabbora-whisper-turbo](https://huggingface.co/OxHazem/sabbora-whisper-turbo) / small | **no licence declared; manual gate** | 111 MB adapter / 0.97 GB | Whisper method | not stated | — |
| [Audar-ASR-V1-Turbo](https://huggingface.co/audarai/Audar-ASR-V1-Turbo) | **AudarAI Community License: research and limited commercial use only** | 2.35B / 4.70 GB; Q4 GGUF 1.28 GB | not documented | — | CPU via llama.cpp |
| [nemotron-3.5-asr-streaming-0.6b](https://huggingface.co/nvidia/nemotron-3.5-asr-streaming-0.6b) | OpenMDW-1.1, commercial use stated | 0.64B / 2.55 GB; q8 GGUF 0.74 GB | not mentioned | yes | NVIDIA GPU target; CPU not stated |
| [stt_ar_fastconformer_hybrid_large_pc_v1.0](https://huggingface.co/nvidia/stt_ar_fastconformer_hybrid_large_pc_v1.0) | CC-BY-4.0 | 0.42 GB (.nemo) | not checked | yes | not checked |
| [seamless-m4t-v2-large](https://huggingface.co/facebook/seamless-m4t-v2-large) | **CC-BY-NC-4.0** | 2.31B / ~9.2 GB | — | — | — |
| [mms-1b-all](https://huggingface.co/facebook/mms-1b-all) | **CC-BY-NC-4.0** | 0.96B | — | — | — |
| [Omnilingual ASR](https://github.com/facebookresearch/omnilingual-asr) | Apache-2.0; [lang list](https://raw.githubusercontent.com/facebookresearch/omnilingual-asr/main/src/omnilingual_asr/models/wav2vec2_llama/lang_ids.py) includes arz_Arab | 300M–7B; 1.3–30 GB | not mentioned | not mentioned | 2–17 GiB VRAM; <40 s clips except "Unlimited" variants |
| [Voxtral-Mini-4B-Realtime-Arabic](https://huggingface.co/mistralai/Voxtral-Mini-4B-Realtime-Arabic) | Apache-2.0; arz listed; trained for Arabic code-switching | 4.43B / 8.86 GB | not described | not checked | not stated |
| [Voxtral-Small-24B](https://huggingface.co/mistralai/Voxtral-Small-24B-2507) | Apache-2.0; **Arabic not in its language list** | 24B / ~48 GB | — | — | — |
| [Qwen3-ASR-1.7B](https://huggingface.co/Qwen/Qwen3-ASR-1.7B) | Apache-2.0 | 2.35B / 4.7 GB | not checked | not checked | not checked |

- Cohere-arabic card: "exhibits inconsistent performance on code-switched audio"; language must be specified; no timestamps or diarization; hallucinates on non-speech (use VAD). — [card](https://huggingface.co/CohereLabs/cohere-transcribe-arabic-07-2026)
- Cohere recommends Transcribe 2.0 over the Arabic model for new Arabic projects; the hosted API has a rate-limited free tier, production needs paid Model Vault. — [docs](https://docs.cohere.com/docs/transcribe)
- Cohere says it did not explicitly train 2.0 for code-switching; no streaming. — [arXiv 2612.19230](https://arxiv.org/html/2612.19230v1) (the "not explicitly trained" and no-streaming statements are in the paper text)
- Cohere 2.0 auto language detection lowers Arabic-English WER by 5.83 pp on SwitchLingua versus forcing a language. — [card](https://huggingface.co/CohereLabs/cohere-transcribe-2.0), [paper](https://arxiv.org/html/2612.19230v1)
- Third-party speed test (English audio, so speed only): CPU 4 cores, 17-minute recording: Cohere 2B 6.8x real time, 4.56 GB peak RAM; nano 22.2x, 1.14 GB; Whisper turbo with VAD 7.2x. GPU weights: 4.04 GiB (2B), 0.87 GiB (nano). — [computingforgeeks](https://computingforgeeks.com/cohere-transcribe-2-self-hosted/)
- **Jais-ASR needs `code_switch=True`** in the chat template to keep English/French/Spanish/Italian in original script; it is commented out in the quick-start code. It has an `EG` language setting and returns `[IFM-NoTranscript]` on non-speech. — [README](https://huggingface.co/IFM/Jais-ASR/raw/main/README.md)
- QwenCleo: trained on "hundreds of hours of Egyptian podcast speech"; states English terms stay in Latin script; limitations: noisy far-field audio and pure English. — [README](https://huggingface.co/mohammedaly22/QwenCleo-ASR/raw/main/README.md)
- Parakeet-tdt-0.6b-v3 has no Arabic result (n/a) on the SwitchLingua table. — [arXiv 2612.19230](https://arxiv.org/html/2612.19230v1)
- faster-whisper is MIT and supports `word_timestamps=True`. — [repo](https://github.com/SYSTRAN/faster-whisper)

### Inferences
- "Word timestamps" from Cohere 2.0 and Whisper on Arabic are not validated by anything read here.
- Seamless and MMS are out for any commercial product; Audar, GPL and unlicensed models are risky for redistribution.
- NVIDIA Canary-1b-v2 and Parakeet v3 should be excluded for Arabic (Parakeet: table above; Canary's European-only scope seen only in search summaries: UNVERIFIED).

### Gaps
- Qwen-Omni was not examined directly (the Sada paper reproduces leaderboard rows for Qwen3-Omni, but not for Egyptian or code-switching specifically).
- Whisper LICENSE files were not opened; licences are from Hugging Face tags.
- Punctuation and timestamp support for QwenCleo and Jais is undocumented: must be tested.
- Licences of QwenCleo's training audio (podcasts) and the ArzEn-derived fine-tunes' data are unknown.

## Q3. What do users and error analyses report about translating, transliterating or dropping the second language? Is large-v3/turbo worse or better than large-v2?

### Takeaway
Stock Whisper commonly writes English in Arabic script, translates, or drops it in Arabic-English audio; this is documented by a paper's error analysis and by developer measurements. There is no clean evidence that large-v2 beats large-v3 here, or the reverse.

### Cited Findings
- Casablanca error analysis (large-v3): "Whisper failed to produce any code-switched words in all scenarios"; with language set to English it translated even with task=transcribe; with auto or Arabic it output only transliterations. — [arXiv 2410.04527](https://arxiv.org/pdf/2410.04527)
- With `language="ar"`, stock Whisper writes English words in Arabic script (developer note; model size not named, no measurements). — [GitHub issue](https://github.com/KareemAllam/meeting-keyword-listener/issues/3)
- Turbo zero-shot English recall 19.0% on ArzEn test. — [sabbora card](https://huggingface.co/OxHazem/sabbora-whisper-turbo)
- openai/whisper discussion (French, Hebrew, Ukrainian, Spanish with English; no Arabic-English report): users report whole-file translation; one estimates 20–50% of the time; a commenter notes Whisper picks one language from the first 30 s. No maintainer statement on the page. — [discussion #49](https://github.com/openai/whisper/discussions/49)
- Counter-report: one user found large-v3 handles Hinglish switching reasonably. — [HF discussion 207](https://huggingface.co/openai/whisper-large-v3/discussions/207)
- ServiceNow (no Arabic pairs): Whisper without a language parameter translates code-switched audio to English; turbo ranked last. — [blog](https://huggingface.co/blog/ServiceNow-AI/code-switching)
- v2 vs v3, Egyptian (Casablanca, not CS-filtered): v3 slightly better (59.11 vs 61.99 raw WER); averages across dialects are near-equal. — [Table 3](https://arxiv.org/pdf/2410.04527)
- v2 vs v3 vs turbo, Egyptian CS (QwenCleo's test, inconsistent rows, see Q1-B): CS WER v3 59.32, turbo 66.08, v2 66.85. — [card](https://huggingface.co/mohammedaly22/QwenCleo-ASR)
- Turbo mixat fine-tune card advises leaving language unset for CS speech; reports English kept in Latin script 73.5% vs 24.6% for base turbo. — [card](https://huggingface.co/KhaledAlMarri/whisper-large-v3-turbo-mixat-emirati) (search summary only: UNVERIFIED)

### Inferences
- The community habit of preferring large-v2 for code-switching is not supported by anything found here.
- Forcing `language="ar"` on stock Whisper is a likely cause of Arabic-script English; code-switch fine-tunes are decoded with `ar` successfully (sabbora), so the behaviour is model-specific.
- WER alone hides script failures: Jais's benchmark accepts either script, so its CS numbers say nothing about whether English comes out in Latin letters.

### Gaps
- No SYSTRAN/faster-whisper issue specific to Arabic-English was found.
- No head-to-head v2/v3/turbo study on ArzEn.

## Q4. Does any model publish a result on Egyptian-English intra-sentential switching? Which should be primary and fallback?

### Takeaway
Yes, but only small community fine-tunes (self-reported) and commercial APIs; no major open-model vendor publishes an ArzEn or Egyptian-English code-switching result that was found. Primary/fallback should be confirmed by a short bake-off on real target audio.

### Cited Findings
- Egyptian-English results exist for: sabbora (ArzEn test 18.8/25.5 WER) — [card](https://huggingface.co/OxHazem/sabbora-whisper-turbo); QwenCleo (20.75 CS WER, own set) — [card](https://huggingface.co/mohammedaly22/QwenCleo-ASR); ArzEn-LLM Whisper small/medium (32.6/31.1) — [paper](https://arxiv.org/html/2406.18120v1); private models (13.37) — [repo](https://github.com/AwkAmr/actually-fahmak); Scribe v2 (13.1, re-recorded scripts) — [paper](https://arxiv.org/pdf/2605.19069).

### Inferences (recommendation, not measured fact)
1. **Primary (provisional): QwenCleo-ASR.** Only licence-clean, downloadable model found that is built for this exact case and reports it, with Latin-script preservation claimed. Risk: single author, self-reported, unexplained table inconsistency.
2. **Fallback: Jais-ASR with `code_switch=True`, `language="EG"` or auto.** Best open-weight Egyptian figure in a third-party test (16.55 WER) and a vendor-reported lead on heavy code-switching. Needs ~12 GB GPU. If GPU is that large and the bake-off favours it, swap it to primary.
3. **Infrastructure fallback (CPU-only or timestamps required): cohere-transcribe-2.0** with auto language. Released early December 2026, little independent testing, no Egyptian figure.
4. Avoid stock Whisper. If a Whisper pipeline is mandatory, use an Egyptian CS fine-tune (IbrahimAmin small, Apache-2.0); note it is much smaller and its published numbers are not on ArzEn.
- Bake-off: 20–30 clips of real meeting speech with hand-typed mixed-script references; score WER, CER and the share of English words emitted in Latin script; include the example sentence, far-field audio and silence.
- For word timestamps with a model that lacks them, a separate forced aligner would be needed (not researched).

### Gaps
- No evidence on meeting-room/far-field Egyptian audio, diarization, or long-file behaviour for any of the three picks.
- CPU viability of QwenCleo is unknown (the Qwen3-ASR base was not checked for a CPU path).
- Vendor-reported Jais CS lead is on a private set and cannot be reproduced.
