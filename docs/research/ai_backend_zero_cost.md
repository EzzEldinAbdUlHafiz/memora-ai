# AI models, retrieval, backend and compute at zero new cost (all pages fetched 30 December 2026)

## KQ1. Free API tiers: limits, billing, commercial use, privacy

### Takeaway
Only two free APIs combine published free limits with no-training terms: **Groq** (ASR + LLM, 2 h of audio/day per Whisper model) and **Cloudflare Workers AI** (ASR + LLM + embeddings, about 3.3 h of audio/day, all sharing one budget). Gemini and OpenRouter free Gemma must be excluded for real conversations; GitHub Models no longer exists; Hugging Face and Cerebras are no longer usable for free.

### Cited Findings

**Groq**
- Free-plan rows (embedded as `freeRows` in the page; the visible caption wrongly says "Developer plan"): gpt-oss-120b, gpt-oss-20b, qwen3.8-27b each 10 RPM, 100 requests/day, 8K tokens/min, 200K tokens/day. whisper-large-v3 and -turbo each 10 RPM, 100 requests/day, 1,800 audio s/hour, 7,200 audio s/day. Limits are per organisation; over-limit gives HTTP 429 — [Groq rate limits](https://console.groq.com/docs/rate-limits)
- Audio upload limit on free tier: 25 MB per file (100 MB dev tier); audio is downsampled to 16 kHz mono — [Groq speech-to-text](https://console.groq.com/docs/speech-to-text)
- Moving from Free to Developer requires adding a payment method; Developer is billed by usage — [Groq billing FAQ](https://console.groq.com/docs/billing-faqs)
- Llama 3.1 8B and 3.3 70B left free/developer tiers on 16 Aug 2026; qwen3-32b and Llama 4 Scout on 17 Jul 2026; qwen3.6-27b on 14 Sep 2026 — [Groq changelog](https://console.groq.com/docs/changelog)
- Services Agreement (modified 22 Jun 2026): "Groq is not permitted to use Inputs or Outputs for training or fine-tuning" without permission; no access/retention except as needed to provide the service, reliability and AUP compliance; models are for "preview or production use"; services "are not for consumer use"; use "in a manner intended to avoid incurring Fees" is prohibited — [Groq Services Agreement](https://console.groq.com/docs/legal/services-agreement)
- No retention of inference data by default; abuse/reliability logs may be kept up to 30 days; customers can opt out / enable Zero Data Retention; data stored in US GCP — [Groq: Your Data](https://console.groq.com/docs/your-data)
- Strict (constrained-decoding) JSON schema output is supported on gpt-oss-20b, gpt-oss-120b and qwen3.8-27b; strict mode requires all fields `required` and `additionalProperties:false` — [Groq structured outputs](https://console.groq.com/docs/structured-outputs)
- Third-party sites report that free limits were cut on 14 Dec 2026 to 10 RPM / 100 RPD; the official table now shows exactly those numbers. Many blogs still quote the older, higher limits — [Grizzly Peak](https://www.grizzlypeaksoftware.com/articles/p/groq-free-tier-in-2027-whats-left-after-a-year-of-cuts-veoij16h) (third party), [official page](https://console.groq.com/docs/rate-limits)

**Cloudflare Workers AI**
- 10,000 Neurons/day free, reset 00:00 UTC; on Workers Free, requests fail beyond it (no billing); going over needs Workers Paid at $0.011/1,000 Neurons — [pricing](https://developers.cloudflare.com/workers-ai/platform/pricing/)
- Neuron costs: whisper-large-v3-turbo 46.63/audio min; whisper 41.14/min; bge-m3 1,075/M input tokens; embeddinggemma-2 154/M; bge-reranker-base 283/M; gpt-oss-20b 18,182 in / 27,273 out per M; gemma-4-26b-a4b-it 9,091 / 27,273; qwen3-30b-a3b 4,625 / 30,475; llama-3.3-70b 26,668 / 204,805 — [pricing](https://developers.cloudflare.com/workers-ai/platform/pricing/)
- Per-minute rate limits: ASR 720, text generation 300, embeddings 3,000 — [limits](https://developers.cloudflare.com/workers-ai/platform/limits/)
- "Cloudflare does not use Customer Content processed by Workers AI to train AI models"; inputs/outputs not retained once no longer needed (unless you use storage/logging features such as AI Gateway logs) — [data usage](https://developers.cloudflare.com/workers-ai/platform/data-usage/)
- whisper-large-v3-turbo takes `language`, `initial_prompt`, `vad_filter`; returns segments/VTT; page states zero data retention; no file-size/duration limit stated — [model page](https://developers.cloudflare.com/workers-ai/models/whisper-large-v3-turbo/)

**Google Gemini API (including hosted Gemma and embeddings)**
- Unpaid Services (terms effective 23 Mar 2026): Google uses submitted content and responses to "provide, improve, and develop" products; "human reviewers may read, annotate, and process your API input and output"; "Do not submit sensitive, confidential, or personal information to the Unpaid Services"; only Paid Services may serve users in the EEA/UK/Switzerland; for professional/business use, "not for consumer use"; 18+ — [terms](https://aistudio.google.com/docs/terms)
- Free tier exists for several Flash/Flash-Lite, Transcribe and Live models, Gemma 4, gemini-embedding-001 and -2; every free row says "Used to improve our products: Yes" — [pricing](https://aistudio.google.com/docs/pricing)
- Published free limits include Gemini Transcribe 1: 30 RPM, 100K TPM, 300 requests/day. No Gemma or embedding limits are on the page (per-project values are shown in AI Studio) — [rate limits](https://aistudio.google.com/docs/rate-limits)

**OpenRouter**
- `:free` models: 20 requests/min and 50/day (1,000/day after buying ≥10 credits, i.e. paying) — [limits](https://openrouter.ai/docs/api-reference/limits)
- OpenRouter itself does not store prompts by default; some model providers may store or train on inputs; terms (updated 31 Aug 2026) §4.1 say credits must be purchased to make API calls, which conflicts with the free-model docs — [terms](https://openrouter.ai/terms), [data collection](https://openrouter.ai/docs/guides/privacy/data-collection)
- Current free list includes google/gemma-4-31b-it:free and 26b-a4b:free, served **by Google AI Studio**, without structured_outputs support; also GLM-5.3, several Nemotron and small models — [models API](https://openrouter.ai/api/v1/models), [Gemma endpoint](https://openrouter.ai/api/v1/models/google/gemma-4-31b-it:free/endpoints)

**Cerebras**
- Now a one-time $5 promotional credit that expires after 30 days and **requires a valid payment method**; access pauses (no auto-charge) afterwards; Developer tier "not intended for production use" — [pricing](https://www.cerebras.ai/pricing)
- Trial limits: gpt-oss-120b 5 RPM, 30K uncached TPM, 1M tokens/day; qwen-3.8-27b 300 RPM — [rate limits](https://inference-docs.cerebras.ai/support/rate-limits)
- Terms (effective 27 Aug 2024): no right to train on Service Content; no retention period stated — [terms](https://www.cerebras.ai/terms-of-service)

**Mistral**
- "Free mode": "we may use your data (input and output) to train our artificial intelligence models"; you can opt out at any time (Admin > Privacy > Anonymous improvement data) — [help: training](https://help.mistral.ai/en/articles/347617-do-you-use-my-user-data-to-train-your-artificial-intelligence-models), [help: opt out](https://help.mistral.ai/en/articles/455207-can-i-opt-out-of-my-input-or-output-data-being-used-for-training)

**Hugging Face Inference Providers**
- Free users now get **no** monthly credits; must buy credits (PRO gets $2) — [pricing](https://huggingface.co/docs/inference-providers/pricing)

**GitHub Models**
- "As of July 30, 2026, GitHub Models has been fully retired." — [GitHub docs](https://docs.github.com/en/github-models/use-github-models/prototyping-with-ai-models)

### Inferences

**Audio hours per day (arithmetic on the limits above)**
| Service | Calculation | Hours of recording/day |
|---|---|---|
| Groq, one Whisper model | 7,200 s | 2 h/day, max 30 min of audio per clock hour |
| Groq, both Whisper models | 2 × 7,200 s, if the two buckets are really independent (listed per model; not tested) | up to 4 h/day, 1 h/hour |
| Cloudflare turbo, ASR only | 10,000 / 46.63 = 214 min | 3.57 h |
| Cloudflare `whisper`, ASR only | 10,000 / 41.14 = 243 min | 4.05 h |
| Cloudflare turbo + gemma-4-26b summary | assumed 18K in / 2K out tokens per recorded hour (~220 Neurons) + 2,798 | ~3.3 h, nothing left for chat |
| Gemini Transcribe 1 | 300 requests/day; audio per request/token rate not checked | UNVERIFIED (excluded anyway) |

- Groq's caps are per **organisation**, so they are shared by every user of the app. Fine for demo, not for production.
- A 1-hour upload cannot go through one Groq model in one hour (1,800 s/h). Chunk to <25 MB, queue, and throttle; use the second Whisper model or Cloudflare as overflow.
- Groq LLM: 8K tokens/min means long transcripts must be summarised map-reduce in roughly 5K-token chunks with a queue. 100 requests/day is tight for chat.
- Cloudflare chat question (assumed 6K in / 0.5K out): ~68 Neurons on gemma-4-26b, ~145 on qwen3-30b.
- Cloudflare bge-m3 embeddings are almost free (1M tokens ≈ 11% of a day).
- "Not for consumer use" (Groq, Google) refers to who the contracting customer is; a lawyer or lead should confirm a consumer-facing app built by a business is acceptable. Creating several accounts to multiply free quota would likely breach terms.

**Classification**
| Option | Class | Use for private conversations? |
|---|---|---|
| Groq free | Free tier with limits (no card) | Yes: no training; enable ZDR |
| Cloudflare Workers AI free | Free tier with limits | Yes: no training, hard stop |
| Mistral Free mode | Free tier, limits unpublished | Only after opt-out; demo backup |
| Gemini / hosted Gemma free | Free tier with limits | **No** (training + human review) |
| OpenRouter `:free` | Free tier with limits | **No** for Gemma (Google); others provider-dependent |
| Cerebras | Excluded (card, one-off credit) | — |
| HF Inference Providers | Excluded (paid credits) | — |
| GitHub Models | Retired | — |
| Any already-paid company LLM/cloud subscription | Existing paid service to confirm | Ask what the company has and its data terms |

"No card needed" for Groq and Cloudflare free is inferred from the upgrade-requires-payment and fail-on-exceed statements; no page saying it explicitly was opened.

### Gaps
- Mistral free-mode numeric limits and whether a card is needed: docs.mistral.ai tier page timed out; UNVERIFIED.
- Current Gemma/embedding free limits on Gemini: not published on the page.
- Commercial-use clause for Cloudflare's free plan not opened: UNVERIFIED.
- SambaNova, NVIDIA build API, Cohere trial, Together and other providers were not researched.
- Whether Groq ZDR is available on the free plan was not explicitly stated.

## KQ2. Self-hosted LLMs for Egyptian Arabic + English with reliable JSON

### Takeaway
**Gemma 4** (Apache 2.0) is the best-evidenced general choice: 12B for a modest GPU, 26B-A4B/31B for a 24 GB+ GPU. Jais-3 (new, Apache 2.0, 7B) reports strong dialect scores and is worth a head-to-head test. On a CPU-only 8 GB laptop, self-hosting is only good for development with a small model.

### Cited Findings

**Licences (Hugging Face API tags)**
- Apache 2.0: [Gemma 4 E2B/E4B/12B/26B/31B](https://huggingface.co/api/models?author=google&search=gemma-4&limit=60), [Qwen3.5-4B](https://huggingface.co/Qwen/Qwen3.5-4B), [Qwen3.5-9B](https://huggingface.co/Qwen/Qwen3.5-9B), [Qwen3.8-27B](https://huggingface.co/Qwen/Qwen3.8-27B), [Qwen4-35B-A3B](https://huggingface.co/Qwen/Qwen4-35B-A3B) (updated 8 Dec 2026), [gpt-oss-20b](https://huggingface.co/openai/gpt-oss-20b), [Mistral Small 3.2 24B](https://huggingface.co/mistralai/Mistral-Small-3.2-24B-Instruct-2506), [Jais-2-8B](https://huggingface.co/inceptionai/Jais-2-8B-Chat) (gated), [Jais-3-7B GGUF](https://huggingface.co/IFM/Jais-3-7B-GGUF), [Fanar-2-27B](https://huggingface.co/QCRI/Fanar-2-27B-Instruct), [ALLaM-7B preview](https://huggingface.co/humain-ai/ALLaM-7B-Instruct-preview)
- **Non-commercial (exclude)**: [Aya Expanse 8B](https://huggingface.co/CohereLabs/aya-expanse-8b) and [Command R7B Arabic](https://huggingface.co/CohereLabs/c4ai-command-r7b-arabic-02-2025) are CC-BY-NC-4.0
- Restricted/custom: [Llama 3.3 70B](https://huggingface.co/meta-llama/Llama-3.3-70B-Instruct) (llama3.3 licence, manual gate); [Nile-Chat-4B](https://huggingface.co/MBZUAI-Paris/Nile-Chat-4B) (Gemma licence; Egyptian-specific, 2025)

**Sizes and memory**
- Gemma 4 memory (weights + ~20% overhead, excluding KV cache), Q4_0 / 8-bit / BF16: E2B 2.9/5.7/11.4 GB; E4B 4.5/8.9/17.9; 12B 6.7/13.4/26.7; 26B-A4B 14.4/28.8/57.7; 31B 17.5/34.9/69.9 — [Gemma docs](https://gemma.ai/models/gemma-4/)
- Official QAT Q4_0 GGUF files: E2B 3.35 GB, E4B 5.15 GB, 12B 6.98 GB, 26B 14.44 GB (vision/audio projector extra) — [E4B](https://huggingface.co/google/gemma-4-E4B-it-qat-q4_0-gguf), [12B](https://huggingface.co/google/gemma-4-12B-it-qat-q4_0-gguf), [26B](https://huggingface.co/google/gemma-4-26B-A4B-it-qat-q4_0-gguf)
- Ollama download sizes: gemma4 e4b 6.6–9.5 GB, 12b 7.7–8 GB; qwen3.5 4b 3.3–4.0, 9b 6.6–7.6, 27b 17–20 GB — [gemma4](https://ollama.com/library/gemma4), [qwen3.5](https://ollama.com/library/qwen3.5)
- Qwen3.5-4B Q4_K_M GGUF 2.74 GB — [unsloth](https://huggingface.co/unsloth/Qwen3.5-4B-GGUF); Jais-3-7B Q4_K_M 5.59 GB, Q8 9.57 GB, needs a recent llama.cpp (architecture only recently merged) — [IFM GGUF](https://huggingface.co/IFM/Jais-3-7B-GGUF)

**Arabic / Egyptian evidence**
- Independent-of-model-vendor preprint (7 Nov 2026), matched MSA vs Egyptian accuracy: Belebele Gemma-4-31B 94.44 → 92.00, Jais-2-8B 82.11 → 75.11; SIB-200 Gemma 88.84 → 88.15, Jais-2 81.18 → 80.08; DialectalArabicMMLU Gemma 78.98 → 76.08, Jais-2 53.24 → 51.39. 43-task aggregate: Gemma-4-31B 71.81, Qwen3.5-27B 65.96, Qwen3.8-27B 65.15, Jais-2-8B 54.54 — [arXiv 2611.10802](https://arxiv.org/html/2611.10802v1)
- Jais 3 paper (**vendor self-reported**), Table 31. Columns: Dialectal-Arabic-MMLU / FLORES+ dialect translation (judge) / Egyptian transliteration (judge) — [arXiv 2611.10224](https://arxiv.org/pdf/2611.10224)

| Model | DialMMLU | FLORES+ | Translit. EG |
|---|---|---|---|
| gemma-4-E4B-it | 76.59 | 83.97 | 77.52 |
| gemma-4-12B-it | 83.53 | 89.46 | 86.23 |
| gemma-4-31B-it | 89.35 | 92.79 | 91.34 |
| Qwen3.5-4B | 76.48 | 66.61 | 46.66 |
| Qwen3.5-9B | 80.44 | 74.27 | 49.03 |
| Qwen3.8-27B | 86.96 | 81.84 | 64.01 |
| Jais-3-3.7B | 81.55 | 89.02 | 76.22 |
| Jais-3-7B | 83.57 | 90.62 | 76.99 |
| Jais-2-8B-Chat | 54.59 | 79.40 | 88.76 |
| ALLaM-7B preview | 56.61 | 74.47 | 39.71 |
| Fanar-1-9B | 58.21 | 68.35 | 50.18 |
| Fanar-2-27B | 28.15 | 71.23 | 58.45 |

(Values taken from raw PDF text extraction; column mapping follows the table header order.)

**CPU speed**
- CPU-only llama.cpp-based test on a 16-core AMD EPYC (8 generation threads): Qwen3.5-4B 8.48 tok/s, 9B 6.45, 2B 18.38 (third-party showcase) — [igllama](https://bkataru.github.io/igllama/showcase/qwen35-small/)

**Serving**
- llama.cpp (MIT), Ollama (MIT), vLLM (Apache 2.0), all pushed 30 Dec 2026 — [llama.cpp](https://github.com/ggml-org/llama.cpp), [Ollama](https://github.com/ollama/ollama), [vLLM](https://github.com/vllm-project/vllm)

### Inferences
- 4-core/8 GB laptop: expect clearly below the 16-core figures, probably low single digits tok/s for a 4B model. A 2K-token structured summary would take many minutes and prompt processing of an hour-long transcript adds more. Gemma E4B (5.15 GB + KV cache) is very tight with 8 GB. Do not plan the demo around laptop LLM inference.
- Server sizing: 8–12 GB VRAM → Gemma 4 12B Q4 (or Jais-3-7B); 24 GB → Gemma 4 26B-A4B Q4; CPU-only server with ≥16 GB → batch summarisation with 12B, not interactive chat.
- JSON reliability: do not rely on the model. Use constrained decoding (Groq strict mode, llama.cpp/vLLM JSON schema), Pydantic/Zod validation, one retry, and nullable fields for owner/due date so the model is not forced to invent them.
- None of these benchmarks measures Egyptian–English **code-switched meeting transcripts → summary/decisions/tasks**. Build a 20–30 item gold set and compare Gemma 4, gpt-oss-120b, qwen3.8-27b and Jais-3 before locking.

### Gaps
- No code-switching summarisation/extraction benchmark found; no Egyptian numbers for gpt-oss, Llama, Mistral or Qwen4.
- No measured speed for any candidate on a 4-core/8 GB machine.
- Qwen4-35B-A3B: HF safetensors metadata reports 56.8B parameters, inconsistent with the "35B" name; no Arabic evidence read.

## KQ3. Embeddings and reranker

### Takeaway
Use **BGE-M3** (MIT, 1024-d): it is near the top of small models on Arabic retrieval, and the same model is on Cloudflare free tier and self-hostable, so vectors stay compatible. Skip the reranker for the 48-hour build.

### Cited Findings
- Arabic MMTEB retrieval, NDCG@10 average of MIRACL-hard-negatives and MLQA: Llama-Embed-Nemotron-8B 0.7980, Qwen3-Embedding-8B 0.7883, kawn-embed-light 0.7711 (the authors' model), multilingual-e5-large ≈0.7497, BGE-M3 0.7458, EmbeddingGemma-300M 0.7259, Qwen3-Embedding-0.6B 0.6829 (author-reported scores compiled by a vendor paper) — [Misraj, LaTeLL 2026](https://acl-bg.org/proceedings/2026/LaTeLL%202026/pdf/2026.latell-1.47.pdf)
- BGE-M3: 1024 dims, 8,192 tokens, dense + sparse + multi-vector, MIT; weights file 2.27 GB — [model card](https://huggingface.co/BAAI/bge-m3)
- multilingual-e5: MIT; large 1024-d, small 384-d; inputs need `query: ` / `passage: ` prefixes even for non-English — [model card](https://huggingface.co/intfloat/multilingual-e5-large), [e5-small](https://huggingface.co/intfloat/multilingual-e5-small)
- Qwen3-Embedding-0.6B: Apache 2.0, hidden size 1024 — [model card](https://huggingface.co/Qwen/Qwen3-Embedding-0.6B)
- EmbeddingGemma-2: Apache 2.0, 768-d with truncation to 512/256/128, 100+ languages, text-only path ~270M params; no Arabic-specific scores on the card — [model card](https://huggingface.co/google/embeddinggemma-2). EmbeddingGemma-300M uses the Gemma licence and is gated — [card](https://huggingface.co/google/embeddinggemma-300m)
- Arabic-specific: [Arabic-Triplet-Matryoshka-V2](https://huggingface.co/Omartificial-Intelligence-Space/Arabic-Triplet-Matryoshka-V2) is Apache 2.0 (~135M params)
- Small vendor-blog test (203 queries): BGE-M3 best Arabic→Arabic R@1 0.96 vs EmbeddingGemma-300M 0.94; EmbeddingGemma 2 worse at English→Arabic (seen via search summary only, weak) — [via6ai](https://via6ai.com/blog/best-embedding-model-multilingual-rag-english-arabic-test)
- Rerankers: [bge-reranker-v2-m3](https://huggingface.co/BAAI/bge-reranker-v2-m3) and [Qwen3-Reranker-0.6B](https://huggingface.co/Qwen/Qwen3-Reranker-0.6B) are Apache 2.0; Cloudflare offers bge-reranker-base at 283 Neurons/M tokens — [pricing](https://developers.cloudflare.com/workers-ai/platform/pricing/)

### Inferences
- On a CPU server/laptop, multilingual-e5-small (384-d, ~118M params) is the light fallback; BGE-M3 is usable for background indexing. Never mix models in one column.
- A per-workspace memory corpus is small; hybrid + top 8–12 chunks into the LLM is enough. Add a reranker only if the eval set shows wrong chunks ranked first; CPU cross-encoding of 30–50 pairs adds noticeable latency.

### Gaps
- No Egyptian-dialect or code-switched retrieval benchmark found for any embedder.
- No verified CPU embedding throughput.
- Cross-lingual (Arabic query ↔ English passage) evidence is only the small blog test.

## KQ4. Retrieval in PostgreSQL, grounding, and SQLite comparison

### Takeaway
PostgreSQL + pgvector + full-text search is enough. The built-in `arabic` configuration does **not** unify taa marbuta/haa or alef maqsura/yaa, so add a normalisation function and a combined arabic+english+simple tsvector (tested locally, below).

### Cited Findings
- Postgres ships Snowball `arabic` and `english` stemmers — [text search dictionaries](https://www.postgresql.org/docs/current/textsearch-dictionaries.html). The Arabic algorithm strips diacritics/tatweel, maps Arabic digits and normalises hamza forms — [arabic.sbl](https://github.com/snowballstem/snowball/blob/master/algorithms/arabic.sbl)
- pg_trgm ignores non-alphanumerics, supports GIN indexes for LIKE/ILIKE/regex, and offers `word_similarity`; its page does not address non-ASCII text — [pg_trgm](https://www.postgresql.org/docs/current/pgtrgm.html)
- pgvector: HNSW supports `vector` to 2,000 dims and `halfvec` to 4,000; iterative index scans for filtered search (README says enabled by default for HNSW since 1.0); partial indexes for few filter values, partitioning for many; hybrid with Postgres FTS — [pgvector README](https://github.com/pgvector/pgvector). README install instructions reference v1.0.0; repo active 26 Dec 2026, PostgreSQL licence — [LICENSE](https://github.com/pgvector/pgvector/blob/master/LICENSE)
- Supabase publishes a ready RRF hybrid-search SQL function: score = Σ weight/(k + rank), k default 50 in the example — [hybrid search](https://supabase.com/docs/guides/ai/hybrid-search)
- SQLite FTS5: `unicode61 remove_diacritics` is documented for Latin script; `trigram` tokenizer cannot match terms under 3 characters — [FTS5](https://www.sqlite.org/fts5.html). sqlite-vec is Apache-2.0, last push 18 May 2026 — [repo](https://github.com/asg017/sqlite-vec)

**Local test (PostgreSQL 17.12, throwaway `postgres:17-alpine` container, run by this researcher)**
- `arabic` config: أحمد=احمد, إجتماع=اجتماع=الاجتماع, مُحَمَّد=محمد, ٢٠٢٦→2026, الـdeadline→deadline (all good). But الميزانية→`ميزان` while الميزانيه→`ميزانيه`; مستشفى→`مستشفي` while مستشفي→`مستشف` (both **mismatch**). English words are not stemmed ('meetings','deadlines' stay plural; 'the' kept).
- `simple` config does no Arabic normalisation.
- pg_trgm does produce trigrams for Arabic; similarity(الميزانية, الميزانيه)=0.67 raw, 1.0 after normalisation.
- Gotcha: merely deleting tatweel turns للـclient into one token للclient; insert a space between Arabic and Latin first.
- This version passed tests (client, deadline, احمد, إجتماع, الميزانية, ميزانية, مستشفي all matched; broken plural مستشفيات and dialect verb بعت↔هنبعت did **not**):

```sql
CREATE FUNCTION ar_norm(t text) RETURNS text LANGUAGE sql IMMUTABLE PARALLEL SAFE AS $$
 SELECT translate(
   regexp_replace(
     regexp_replace(regexp_replace(lower(normalize(t, NFKC)), '[ً-ٰٟ]', '', 'g'),
       '([ء-ي])ـ*([a-z0-9])', '\1 \2', 'g'),
     'ـ', '', 'g'),
   'أإآٱىةؤئ٠١٢٣٤٥٦٧٨٩', 'اااايهوي0123456789') $$;
CREATE FUNCTION mix_tsv(t text) RETURNS tsvector LANGUAGE sql IMMUTABLE PARALLEL SAFE AS $$
 SELECT to_tsvector('english'::regconfig, ar_norm(t))
     || to_tsvector('simple'::regconfig, ar_norm(t))
     || to_tsvector('arabic'::regconfig, ar_norm(t)) $$;
-- column: tsv tsvector GENERATED ALWAYS AS (mix_tsv(body)) STORED
-- query: websearch_to_tsquery('english',ar_norm(q)) || websearch_to_tsquery('simple',ar_norm(q))
--        || websearch_to_tsquery('arabic',ar_norm(q))
```

### Inferences (design recommendations, not sourced benchmarks)
- Retrieval: FTS (GIN) + pg_trgm (GIN on `ar_norm(body)`, catches dialect clitics like ه/ب/مش and ASR spelling drift) + BGE-M3 cosine; fuse with RRF. The semantic leg covers morphology and Arabic/English synonyms that FTS misses.
- Chunking: group whole speaker turns into ~300–500 tokens with 1–2 turns overlap; never split a turn unless oversized; store meeting_id, workspace_id, speaker(s), start_ms, end_ms; prefix title/date to the embedded text; also embed the meeting summary.
- Isolation: `workspace_id NOT NULL` on every row, filtered in SQL plus row-level security. At hackathon scale, skip HNSW or use exact scan over a B-tree-filtered set (perfect recall); add HNSW with iterative scan when tables grow.
- Anti-hallucination: give the LLM numbered chunks; require JSON `{answerable, claims:[{text, chunk_id, quote}]}`; server checks each chunk_id was retrieved and each quote is a substring of that chunk after `ar_norm`; drop failing claims; if none survive or retrieval is weak, answer "not found in your recordings". Apply the same quote check to extracted decisions and tasks. A quote check proves the quote exists, not that the claim follows from it.
- Transcripts are untrusted input: chat LLM should have no write tools (prompt injection from recorded speech).
- Proactive suggestions: no extra model needed; a nightly job over `tasks`/`decisions` tables (overdue, unowned, repeated topic) plus one LLM phrasing call.
- SQLite (FTS5 + sqlite-vec) would work for an on-device offline store but has no built-in Arabic stemming/normalisation and no multi-user RLS; choose Postgres for the server.

### Gaps
- Not tested: Supabase Postgres image specifically, dialect-heavy corpus recall, performance.
- Behaviour of pg_trgm with non-UTF8/C locale not tested (test used default UTF-8).

## KQ5. Memory layers

### Takeaway
For 48 hours, plain LLM extraction into typed Postgres tables is simpler, citable and testable; none of mem0, Graphiti, Letta, LangMem or supermemory saves clear time for meeting summaries/decisions/tasks.

### Cited Findings
- mem0 (Apache-2.0): self-hosted server via Docker; default LLM and embedder are OpenAI (paid) and must be swapped; add = one LLM call that only accumulates facts (no UPDATE/DELETE); hybrid semantic+BM25+entity retrieval; its benchmark numbers come from the managed platform — [README](https://github.com/mem0ai/mem0)
- Graphiti (Apache-2.0): needs a graph store (Neo4j, FalkorDB, Neptune or embedded option), Python 3.11+, structured output; warns "Smaller models often return JSON that doesn't match the requested schema" — [README](https://github.com/getzep/graphiti)
- Maintenance/licences: [Letta](https://github.com/letta-ai/letta) Apache-2.0 (last push 18 Oct 2026), [LangMem](https://github.com/langchain-ai/langmem) MIT, [supermemory](https://github.com/supermemoryai/supermemory) MIT

### Inferences
- A temporal knowledge graph costs many LLM calls per episode, which free-tier caps (100 requests/day on Groq) cannot absorb.
- Schema: meetings, segments, chunks, summaries, decisions, tasks, people; each extracted row holds source segment ids and quote.

### Gaps
- Letta, LangMem and supermemory READMEs were not read; judgement on them rests on general architecture knowledge.

## KQ6. Backend, open-source platforms, job queues

### Takeaway
**FastAPI + PostgreSQL/pgvector + Procrastinate** is the recommended path (Python is where the AI tooling is). If the team prefers TypeScript end to end: Hono/Fastify + pg-boss. Avoid full self-hosted Supabase unless the team already runs it.

### Cited Findings (GitHub API, 30 Dec 2026)
- MIT and active: [FastAPI](https://github.com/fastapi/fastapi), [Hono](https://github.com/honojs/hono), [Fastify](https://github.com/fastify/fastify), [NestJS](https://github.com/nestjs/nest), [Better Auth](https://github.com/better-auth/better-auth), [pg-boss](https://github.com/timgit/pg-boss), [Procrastinate](https://github.com/procrastinate-org/procrastinate)
- [pgmq](https://github.com/pgmq/pgmq): PostgreSQL licence, active. [Appwrite](https://github.com/appwrite/appwrite): BSD-3-Clause, active.
- [Supabase](https://github.com/supabase/supabase): Apache-2.0; its self-host compose file runs ~13 services (studio, gateway, auth, rest, realtime, storage, imgproxy, meta, functions, db, pooler…) — [docker-compose](https://github.com/supabase/supabase/blob/master/docker/docker-compose.yml)
- [PocketBase](https://github.com/pocketbase/pocketbase): MIT, SQLite-based, pre-1.0; the GitHub repo is **archived** and its README says it moved to https://ganigeorgiev.com/pocketbase/pocketbase
- [ParadeDB](https://github.com/paradedb/paradedb) (BM25 in Postgres) is AGPL-3.0.

### Inferences
- Queue: Procrastinate (Python) or pg-boss (Node) gives retries and scheduling on the same Postgres; no Redis. Set queue concurrency/throttling to respect ASR/LLM free caps.
- Auth: with FastAPI use a small JWT/OIDC layer or an existing company IdP; with Node use Better Auth. PocketBase conflicts with the Postgres+pgvector plan.
- 8 GB laptops can run Postgres + API + worker comfortably, not full Supabase plus a model.

### Gaps
- No load or setup-time comparison; framework choice is judgement.

## KQ7. No-cost GPU compute

### Takeaway
No free GPU option is suitable for production serving. Demo: Kaggle/Colab for batch or a short session, Modal's monthly credit if the team accepts a card/budget risk; Oracle A1 is a free CPU host, not a GPU.

### Cited Findings
- Colab free: no web services unrelated to interactive compute; using it mainly via a web UI, SSH or remote desktop may be terminated; ≤12 h sessions; GPUs heavily restricted — [Colab FAQ](https://research.google.com/colaboratory/faq.html)
- Kaggle: ~30 GPU h/week (third-party report) — [Fastero](https://fastero.com/blog/kaggle-gpu). Official terms page did not render: serving rules UNVERIFIED — [Kaggle terms](https://www.kaggle.com/terms)
- Lightning AI Free: one CPU Studio that restarts every 4 hours, 50 GB storage; no free GPU hours listed on the pricing page — [pricing](https://lightning.ai/pricing)
- Modal Starter: $30/month compute included; usage beyond is **billed**; T4 $0.000150/s, L4/A10/L40S more (A10 $0.000275, L40S $0.000553) — [pricing](https://modal.com/pricing)
- HF ZeroGPU: daily quota 5 min free account (2 min anonymous); free accounts older than 30 days may host up to 2 ZeroGPU Spaces; Gradio only — [docs](https://huggingface.co/docs/hub/spaces-zerogpu)
- Oracle Always Free Ampere A1: **2 OCPUs and 12 GB** total (1,500 OCPU-h and 9,000 GB-h/month), 200 GB block storage; instances idle for 7 days (CPU, network and memory <20% at 95th percentile) may be reclaimed — [Oracle docs](https://docs.oracle.com/en-us/iaas/Content/FreeTier/freetier_topic-Always_Free_Resources.htm)

### Inferences
- $30 / $0.54 per hour ≈ 55 T4-hours/month (CPU/RAM charges reduce this). Scale-to-zero makes this workable for demo ASR; set a workspace budget. Classify "free tier with limits; can bill".
- Oracle A1 can host API + Postgres for a demo (commonly needs a card at sign-up: UNVERIFIED). Too small for interactive LLM.
- Classification: Colab/Kaggle = free tier, demo/batch only; ZeroGPU = demo toy; Lightning = no free GPU; Modal = credit with billing risk; Oracle = free with limits (CPU); company server/GPU = existing resource to confirm (decides the whole plan).
- **Recommended plan:** provider-agnostic OpenAI-compatible interface; demo on Groq + Cloudflare with consented/synthetic recordings; production on a company-owned GPU (≥16–24 GB) running faster-whisper + vLLM/llama.cpp + BGE-M3. If no server/GPU exists, production at zero cost is not realistic beyond a few hours of audio per day for the whole user base.

### Gaps
- Modal card requirement, Kaggle and Oracle sign-up/terms: UNVERIFIED.
- Whether the team has a server or GPU: unknown; ask first.
