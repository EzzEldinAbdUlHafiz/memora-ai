# Measurements

Everything here was measured on this project's own machines on 30 and 31 December 2026. Nothing is
taken from a model's own claims. Where a number is an estimate, it says so.

**Test machine:** laptop, Intel i5-1240P, 8 GB of memory, speech engine on the processor with 4
threads unless stated. Per-clip results are in `backend/samples/` (not in version control).

## Accuracy

Word error rate: the share of words that came out wrong. Lower is better.

Two sets of clips were used:

- **Interview clips:** 40 clips of spontaneous Egyptian speech with English mixed in, from the ArzEn
  corpus (320 words).
- **Work-talk clips:** 60 clips of clear Egyptian speech full of English work terms, from the Perle
  benchmark (948 words, 261 of them English). These are read sentences, not spontaneous speech.

| Model | Interview clips | Work-talk clips | English kept in Latin letters (of 261) | Speed | Peak memory |
| --- | --- | --- | --- | --- | --- |
| **QwenCleo-ASR** (the one in use) | 45.6% | **14.3%** | 226 | 1.1 to 1.2× real time | 3.1 to 3.4 GB |
| Cohere Transcribe 2.0 | **34.4%** | 20.0% | 167 | 2.2 to 2.3× | 3.4 to 3.5 GB |
| Cohere Transcribe 2.0 nano | 48.8% | 31.8% | 85 | 7.3 to 7.7× | 1.2 GB |
| Whisper small, Egyptian fine-tune | not valid | 33.4% | 204 | 1.1 to 1.7× | 0.65 GB |
| Whisper large-v3-turbo, Egyptian fine-tune | not run | 27.5% on 31 clips | 121 of 141 | 0.32× | not recorded |
| NVIDIA Nemotron 3.5 ASR 0.6B | 70.9% | not run | not run | 6.4 to 7.1× | 1.8 GB |

What this shows:

- **QwenCleo is the most accurate on clear speech** and keeps English terms in English letters.
- **Cohere Transcribe 2.0 is better on fast, casual speech** and about twice as fast, but writes
  more English words in Arabic letters. It runs in the same engine, so switching is a settings
  change.
- **Nothing under 2 GB got below about 32%** on clips it had not seen.

Cautions:

- The Egyptian Whisper fine-tunes were trained on the interview corpus. The small one scored 2.2%
  there and 33.4% on unseen clips, so its interview score is meaningless.
- Whether QwenCleo or Cohere saw the work-talk sentences in training is not known.
- Both sets are small and neither is a real meeting. The deciding test is 20 to 30 of your own
  recordings with typed transcripts: `uv run python scripts/evaluate.py <folder>`.

## Speed

| What | Result |
| --- | --- |
| Processor, 40 short clips | 1.2× real time (152 s of audio in 130 s). 8 threads were no faster than 4. |
| Processor, one 63 s recording from the phone | Ready in 82 s, including loading the model |
| Processor, one 45 s recording | Ready in 79 s; 151 s while an app build was running beside it |
| NVIDIA RTX 3050 (4 GB), one 231 s recording | Ready in 19 s |
| NVIDIA RTX 3050, 40 short clips | 7.8× real time |

Estimate, not measured: an hour-long recording should take about an hour on this processor. The
longest recording run on the processor so far is 63 seconds.

## Memory

- The speech engine with QwenCleo: 2.9 GB in use, 3.4 GB at its peak.
- On the NVIDIA card: about 2.8 GB of the card's memory.
- On an 8 GB laptop with the database, API and worker also running, less than 1 GB stays free.

## The whole system

A 231 s recording was sent through the API, worker and engine: 14 transcript pieces, the longest
28 s; search found words in Arabic and English; the audio was gone afterwards. Search did not find
"major", which the model had written in Arabic letters.

With audio kept: the stored file was identical to the upload, seeking worked, and the cleanup job
left it alone.
