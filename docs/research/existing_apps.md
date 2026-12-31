# Existing open-source applications vs TwinMind: fork or not (checked 30 Dec 2026)

Method: shallow, blob-filtered clones and file reads on 30 Dec 2026. Nothing was installed, built or run, so "builds from the repo" is NOT verified for any project. Star counts were scraped from each repo page. "Last commit" is the HEAD commit date. "README claim" marks statements not checked in code.

## Which projects implement most of TwinMind, and on what stack?

### Takeaway
No project checked covers the whole list. The closest are Omi (most features, heavy cloud stack), Speakr (best self-hosted backend, Android-only app, AGPL), Anarlog (MIT, iOS+Android Expo app and a read-only MCP, but tied to Supabase and paid tiers) and OpenWhispr (MIT Expo iOS+Android app, but its backend is not published).

### Cited Findings

Summary table (stars / last commit / licence / mobile / MCP):

| Project | Stars | Last commit | Licence | Mobile | MCP |
|---|---|---|---|---|---|
| [Omi](https://github.com/BasedHardware/omi) | 14,295 | 2026-12-30 | MIT | Flutter iOS+Android | yes, has write tools |
| [Anarlog](https://github.com/fastrepl/anarlog) (ex-Hyprnote) | 15,407 | 2026-12-30 | MIT + commercial `enterprise/` | Expo iOS+Android | yes, hosted-style |
| [OpenWhispr](https://github.com/OpenWhispr/openwhispr) | 14,412 | 2026-12-28 | MIT | Expo iOS+Android | desktop pane only seen |
| [Speakr](https://github.com/murtaza-nasir/speakr) | 4,304 | 2026-12-29 | AGPL-3.0 or paid commercial | [Android](https://github.com/murtaza-nasir/speakr-android) (3 stars, 2026-12-22, AGPL); iOS PWA only | [third-party, MIT](https://github.com/jjsmackay/speakr-mcp) |
| [Chronicle](https://github.com/SimpleOpenSoftware/chronicle) | 80 | 2026-12-12 | MIT | iOS native; Android "planned" | client found, server not seen |
| [Meetily](https://github.com/Zackriya-Solutions/meetily) | 33,860 | 2026-12-25 | MIT | none (no Android/iOS project files) | not found |
| [Vexa](https://github.com/Vexa-ai/vexa) | 3,129 | 2026-12-27 | Apache-2.0 | none seen | yes |
| [Scriberr](https://github.com/rishikanthc/Scriberr) | 3,189 | 2026-09-20 | MIT | none seen (web) | not checked |
| [screenpipe](https://github.com/screenpipe/screenpipe) | 22,906 | 2026-12-29 | [Commercial licence](https://github.com/screenpipe/screenpipe/blob/main/LICENSE.md) | none seen | not checked |
| [Khoj](https://github.com/khoj-ai/khoj) | 38,570 | 2026-12-19 | AGPL-3.0 | none seen | not checked |
| [Open Notebook](https://github.com/lfnovo/open-notebook) | 43,422 | 2026-12-29 | MIT | none seen | not checked |
| [Memos](https://github.com/usememos/memos) | 65,376 | 2026-12-30 | MIT | none in repo | not checked |
| [AFFiNE](https://github.com/toeverything/AFFiNE) | 83,465 | 2026-12-29 | MIT except backend dirs under separate terms ([LICENSE](https://github.com/toeverything/AFFiNE/blob/canary/LICENSE)) | iOS+Android app dirs | not checked |
| [supermemory](https://github.com/supermemoryai/supermemory) | 32,380 | 2026-12-30 | MIT | no mobile app in `apps/` | `apps/mcp` |
| [mem0](https://github.com/mem0ai/mem0) | 71,161 | 2026-12-16 | Apache-2.0 | library, not an app | not checked |
| [Reor](https://github.com/reorproject/reor) | 8,520 | 2025-05-13, archived | AGPL-3.0 | desktop Electron | not checked |

#### Omi
- Features/stack: Flutter app in `app/`, FastAPI backend in `backend/`, MCP server in `backend/utils/mcp_server/`. [repo](https://github.com/BasedHardware/omi)
- Backend env template lists Firebase, Pinecone, Redis, Deepgram, OpenAI, Gemini, Typesense, Stripe, Twilio, PostHog, among others. [backend/.env.template](https://github.com/BasedHardware/omi/blob/main/backend/.env.template)
- Setup doc says a dev harness (`make dev-init`, `make dev-up`) runs Firestore and Auth emulators, Redis and Typesense locally with no cloud accounts. These are emulators, not a production setup. The manual path needs Google Cloud/Firebase, Google and Apple OAuth. [Backend_Setup.mdx](https://github.com/BasedHardware/omi/blob/main/docs/doc/developer/backend/Backend_Setup.mdx)
- "Required for conversation processing": `HOSTED_PUSHER_API_URL` (without it conversations stay in_progress). [.env.template](https://github.com/BasedHardware/omi/blob/main/backend/.env.template)
- Template default `MEMORY_ENABLED=off`. Same file.

#### Anarlog
- MIT for everything except `enterprise/**`; MIT layer includes mobile and community server. [LICENSING.md](https://github.com/fastrepl/anarlog/blob/main/LICENSING.md)
- Expo mobile app with transcription, summary, search, recording modules under `apps/mobile/src/`. [apps/mobile](https://github.com/fastrepl/anarlog/tree/main/apps/mobile)
- Env vars: API URL, Supabase URL/anon key, PostHog, Sentry. [apps/mobile/src](https://github.com/fastrepl/anarlog/tree/main/apps/mobile/src)
- Android/iOS builds first compile a Rust bridge (`cargo xtask mobile-bridge`). [apps/mobile/package.json](https://github.com/fastrepl/anarlog/blob/main/apps/mobile/package.json)
- On-device transcription returns false unless iOS. [on-device-transcription.ts](https://github.com/fastrepl/anarlog/blob/main/apps/mobile/src/data/on-device-transcription.ts)
- Live transcription falls back if `!billing.isPro`; note homes also require Pro. [live-transcription.ts](https://github.com/fastrepl/anarlog/blob/main/apps/mobile/src/data/live-transcription.ts), [note-homes.ts](https://github.com/fastrepl/anarlog/blob/main/apps/mobile/src/data/note-homes.ts)
- API declares paid entitlements `hyprnote_pro`, `hyprnote_lite`. [apps/api/src/main.rs](https://github.com/fastrepl/anarlog/blob/main/apps/api/src/main.rs)

#### OpenWhispr mobile
- "Native iOS and Android companion app", both live in the stores (README claim). Stack: Expo SDK 58, React 19, Drizzle + expo-sqlite, whisper.rn, Sentry. [README](https://github.com/OpenWhispr/openwhispr/blob/main/openwhispr-mobile/README.md)
- Code contains meeting record screen, notes search, note chat, upload, speaker diarization, `actions` table. [openwhispr-mobile](https://github.com/OpenWhispr/openwhispr/tree/main/openwhispr-mobile), [schema.ts](https://github.com/OpenWhispr/openwhispr/blob/main/openwhispr-mobile/src/db/schema.ts)
- Default backend is `https://api.openwhispr.com` (better-auth). [authClient.ts](https://github.com/OpenWhispr/openwhispr/blob/main/openwhispr-mobile/src/lib/authClient.ts). `github.com/OpenWhispr/openwhispr-api` returns 404 and no server is in the mobile folder.
- Also wired to Superwall, RevenueCat, AppsFlyer (optional keys). [.env.example](https://github.com/OpenWhispr/openwhispr/blob/main/openwhispr-mobile/.env.example)

#### Speakr
- README claims: mic/system recording in browser with server-side chunking, upload, self-hosted or cloud transcription, speaker ID, per-tag summary prompts, action-item and calendar extraction, "Ask Ambrose" chat over the whole library with cited passages, folders/tags, sharing with users and groups, password/OIDC/LDAP sign-in, retention, audit log, REST API, webhooks. [README](https://github.com/murtaza-nasir/speakr/blob/master/README.md)
- UI languages listed do not include Arabic. Same README.
- Transcription connectors in code include self-hosted ASR endpoint (WhisperX), OpenAI-compatible Whisper, audio.cpp, OpenASR and others. [connectors/](https://github.com/murtaza-nasir/speakr/tree/master/src/services/transcription/connectors)
- LLM and transcription base URLs are env settings; the example defaults point to OpenRouter and OpenAI and must be changed for zero cost. [env.transcription.example](https://github.com/murtaza-nasir/speakr/blob/master/config/env.transcription.example)
- Inquire (cross-library chat) is off by default (`ENABLE_INQUIRE_MODE=false`); its local embedding model needs no API key (config comment). [env.example](https://github.com/murtaza-nasir/speakr/blob/master/config/env.example)
- Android app: README claims background recording and offline access; code has `RecordingService.kt` and `UploadWorker.kt`. [speakr-android](https://github.com/murtaza-nasir/speakr-android)
- AGPL: offering a modified version to others over a network requires offering source; commercial licence exists for proprietary products. [README](https://github.com/murtaza-nasir/speakr/blob/master/README.md)

#### Chronicle
- Self-hostable; captures audio and generates memories and action items (README claim). Mobile: Rust core + SwiftUI iOS; `mobile/android/` marked planned. [mobile/README](https://github.com/SimpleOpenSoftware/chronicle/blob/main/mobile/README.md)
- Self-hosted ASR providers in `extras/asr-services/` (faster-whisper etc.). [extras/asr-services](https://github.com/SimpleOpenSoftware/chronicle/tree/main/extras/asr-services)

#### Smaller mobile/self-hosted projects from web search (not inspected unless stated)
- [Awaaz](https://github.com/maniratnamm2/Awaaz-Voice-Meeting-Notes): Expo, 0 stars, 2026-12-24, essentially a single `App.tsx`; search summary says it uses Groq cloud Whisper. A starter, not a product.
- [Meeting-Notes](https://github.com/heyitsmiike101/Meeting-Notes) (REST + MCP, desktop client only) and [metups](https://github.com/LyKhan77/metups) (MIT, web): search-summary claims, not verified.

### Inferences
- "Personal vs Business workspaces" was not found as a ready feature in any inspected project. Omi: no workspace/organisation/tenant source files in backend. Speakr has groups and folders, not isolated workspaces. OpenWhispr has spaces/workspaces tied to its closed cloud. Plan to add `workspace_id` yourself.
- "Proactive suggestions" and "decisions" extraction were not verified in any project.

### Gaps
- GitHub API search was rate limited after the first few queries, so topic/API search coverage is partial; web search filled some of it.
- Vexa, Meetily, Scriberr, Khoj, Open Notebook, Memos, AFFiNE, supermemory were checked only at licence/tree level.
- thinkany note apps and Echos/Voiceliner were not inspected.

## Source inspection of the best five: mobile, background recording, STT config, isolation, MCP, external services

### Takeaway
Background recording exists in code for Omi, OpenWhispr, Anarlog and Speakr Android. A self-hosted Whisper endpoint can be set in Omi, Speakr, and (partly) Anarlog and OpenWhispr; OpenWhispr restricts custom providers to iOS.

### Cited Findings

**Omi**
- Mobile app exists: `app/` (Flutter).
- Background recording: Android manifest declares `FOREGROUND_SERVICE_MICROPHONE` and microphone service types; iOS `Info.plist` declares `audio` background mode. [AndroidManifest](https://github.com/BasedHardware/omi/blob/main/app/android/app/src/main/AndroidManifest.xml), [Info.plist](https://github.com/BasedHardware/omi/blob/main/app/ios/Runner/Info.plist). Phone-mic code: `app/lib/services/audio_sources/microphone_input.dart`, `app/ios/Runner/RecorderHostApiImpl.swift`. A `phone_microphone_gate.dart` experiment flag exists. [services](https://github.com/BasedHardware/omi/tree/main/app/lib/services)
- STT: `SttProvider` enum has `custom`, `customLive`, `localWhisper`, plus Deepgram, OpenAI, Gemini, fal. [stt_provider.dart](https://github.com/BasedHardware/omi/blob/main/app/lib/models/stt_provider.dart); [custom-stt doc](https://github.com/BasedHardware/omi/blob/main/docs/doc/developer/custom-stt.mdx)
- Auth/isolation: Firebase Auth in the app ([auth_service.dart](https://github.com/BasedHardware/omi/blob/main/app/lib/services/auth_service.dart)); MCP auth context carries a `uid` and scopes, via OAuth bearer or MCP keys ([auth.py](https://github.com/BasedHardware/omi/blob/main/backend/utils/mcp_server/auth.py)). `ADMIN_KEY_AUTH_ENABLED` defaults true and enables an `ADMIN_KEY<uid>` bypass; must be set false ([.env.template](https://github.com/BasedHardware/omi/blob/main/backend/.env.template)).
- MCP: includes write tools (e.g. `create_memories`), so it must be cut down to be read-only. [mcp_context.py](https://github.com/BasedHardware/omi/blob/main/backend/utils/mcp_context.py)

**Speakr**
- No iOS app; Android native app is separate.
- Per-user API tokens, hashed, with scopes (read etc.); a token with NULL scopes is full access. [api_token.py](https://github.com/murtaza-nasir/speakr/blob/master/src/models/api_token.py)
- MCP: third-party speakr-mcp, MIT, read-only by default (3 write tools opt-in), tools for recording search, get, transcript, inquire; uses per-person token or SSO (README claim). [speakr-mcp](https://github.com/jjsmackay/speakr-mcp)
- Audio deletion: `DELETION_MODE=audio_only` keeps transcript/summary and deletes audio, but it is part of retention rules; delete-immediately-after-transcription was not found. [env.example](https://github.com/murtaza-nasir/speakr/blob/master/config/env.example)
- External services needed: a transcription endpoint and an LLM endpoint, both self-hostable. No Firebase/Pinecone seen.

**Anarlog**
- Background recording: `enableBackgroundRecording: true` (expo-audio) in app config; recorder in `src/audio/use-session-recorder.ts`, recovery in `recover-recordings.ts`. [apps/mobile](https://github.com/fastrepl/anarlog/tree/main/apps/mobile)
- STT: provider list includes `custom` with `base_url`; also openai, groq, deepgram. [provider-transcription.ts](https://github.com/fastrepl/anarlog/blob/main/apps/mobile/src/data/provider-transcription.ts)
- Audio retirement logic exists in `session-audio-retirement.ts`; its trigger was not traced.
- MCP: read-only-looking tools list_meetings, get_meeting, get_meeting_transcript, get_recurring_meeting_history, export_meeting; search is title/ID substring only, not transcript search. [mcp.rs](https://github.com/fastrepl/anarlog/blob/main/crates/api-cloud/src/mcp.rs)
- MCP auth: OAuth token for `/mcp`, or `anl_` API keys; per-user via `claims.sub` / `user_id` passed to Supabase RPC with the service-role key. [auth.rs](https://github.com/fastrepl/anarlog/blob/main/crates/api-cloud/src/auth.rs), [state.rs](https://github.com/fastrepl/anarlog/blob/main/crates/api-cloud/src/state.rs). Cloud API requires a Supabase URL and service-role key.
- External services: Supabase; hosted extras include Stripe, Resend, PostHog, Sentry, pyannote. [env.rs](https://github.com/fastrepl/anarlog/blob/main/apps/api/src/env.rs). Which are mandatory to boot was not determined.

**OpenWhispr mobile**
- Background recording: iOS `UIBackgroundModes: ["audio"]`, expo-audio `enableBackgroundRecording: true`. [app.base.json](https://github.com/OpenWhispr/openwhispr/blob/main/openwhispr-mobile/app.base.json). The `live-pcm-streaming` and `background-uploader` native modules have iOS code only.
- Custom server: provider ids openai, groq, openrouter, custom ([mobileProviders.ts](https://github.com/OpenWhispr/openwhispr/blob/main/openwhispr-mobile/src/lib/mobileProviders.ts)); the `providers` mode is filtered out unless `Platform.OS === 'ios'` ([inferenceModes.ts](https://github.com/OpenWhispr/openwhispr/blob/main/openwhispr-mobile/src/lib/inferenceModes.ts)).
- Android builds come from an `android/beta` branch and native Android build validation is not in CI. [README](https://github.com/OpenWhispr/openwhispr/blob/main/openwhispr-mobile/README.md)
- Isolation and sync are server-side in the unpublished API; no mobile MCP.

**Chronicle**
- iOS only today; auth in `backend/.../auth.py`; user isolation not inspected.

### Inferences
- External services to self-host, rough count: Omi 6+ (Firebase/Firestore, Redis, Typesense, Pinecone or alternative path, STT, LLM, pusher); Anarlog Supabase (itself a multi-container stack) + API + STT + LLM; Speakr app + STT + LLM; OpenWhispr requires you to write the backend.

### Gaps
- Arabic and code-switching quality of any of these pipelines was not tested; Arabic UI/RTL support was not checked in the mobile apps.
- Per-route user_id enforcement was not audited in any backend.

## Licence impact for a commercial closed or hosted product

### Takeaway
MIT/Apache (Omi, OpenWhispr, Anarlog outside `enterprise/`, Meetily, Vexa, Chronicle) allow closed hosted use with notices; AGPL (Speakr, its Android app, Khoj, Reor) requires source offer or a commercial licence; screenpipe is commercial.

### Cited Findings
- MIT: [Omi](https://github.com/BasedHardware/omi/blob/main/LICENSE), [OpenWhispr mobile (Gizmo Labs 2026)](https://github.com/OpenWhispr/openwhispr/blob/main/openwhispr-mobile/LICENSE), [Anarlog](https://github.com/fastrepl/anarlog/blob/main/LICENSE), [Meetily](https://github.com/Zackriya-Solutions/meetily/blob/main/LICENSE.md); Apache-2.0: [Vexa](https://github.com/Vexa-ai/vexa/blob/main/LICENSE).
- Anarlog `enterprise/**` needs a written commercial agreement. [LICENSING.md](https://github.com/fastrepl/anarlog/blob/main/LICENSING.md)
- Speakr dual AGPL/commercial. [README](https://github.com/murtaza-nasir/speakr/blob/master/README.md). Commercial licence is presumably paid, which breaks the zero-cost rule if closed source is required (inference).

### Inferences
- Brand names and logos should be replaced in any fork (trademarks are not granted by MIT).

### Gaps
- Licences of bundled models and third-party dependencies were not audited. Not legal advice.

## Fork / do not fork, and 48-hour difficulty

### Takeaway
Do not fork any of them wholesale for the stated product. Build a thin backend and app, lifting pieces. The one exception: if publishing source under AGPL is acceptable and iOS can be a gap or a separate build, deploying Speakr + Speakr Android + speakr-mcp is the fastest demo.

### Cited Findings
(Verdicts are judgements built on the findings above.)

### Inferences
| Candidate | Verdict | 48h difficulty | Main reason |
|---|---|---|---|
| Omi | Do not fork | Very high | ~31,700 files, Firebase-centred cloud stack, wearable-first, MCP has writes |
| Anarlog | Do not fork | High | Supabase + Rust bridge build + Pro gating; Android has no on-device STT; MCP lacks transcript search |
| OpenWhispr mobile | Do not fork the app as a base unless the team is Expo-strong and writes a compatible API | High | Backend unpublished; custom STT iOS-only; dictation-keyboard and paywall code to strip |
| Speakr | Conditional: fork only if AGPL is acceptable | Low-medium for web+Android; high if iOS native is mandatory | Backend already does most features; no iOS app, no Arabic UI, no workspaces |
| Chronicle | Do not fork | High | No Android app |
| Meetily, Scriberr, Vexa | Do not fork | High | No mobile app; Vexa is meeting-bot oriented |
| screenpipe | Do not use | - | Commercial licence |
| Khoj, Reor | Do not fork | High | AGPL, no mobile; Reor archived |
| Open Notebook, Memos, AFFiNE, supermemory, mem0 | Do not fork | High | Not recording products; no capture pipeline verified |

- Adding missing items to Speakr (inference, unestimated by testing): workspaces (schema + every query), immediate audio deletion (small hook after transcription), decisions extraction (prompt), Arabic UI (translation + RTL), iOS app (the large item), proactive suggestions.

### Gaps
- Nothing was built; build risk for each repo is unknown.

## Pieces worth lifting under permissive licences

### Takeaway
Best lifts: Expo background-recording setup and recorder recovery from Anarlog/OpenWhispr, and the tool design of speakr-mcp (MIT).

### Cited Findings
- Recorder with recovery (MIT): Anarlog `apps/mobile/src/audio/use-session-recorder.ts`, `recorder-status.ts`, `recover-recordings.ts`, `prepare-session-recording.ts`. [link](https://github.com/fastrepl/anarlog/tree/main/apps/mobile/src/audio)
- Upload queue (MIT): Anarlog `apps/mobile/src/attachment-sync/upload-runner.ts`, `upload-policy.ts`. [link](https://github.com/fastrepl/anarlog/tree/main/apps/mobile/src/attachment-sync)
- OpenAI-compatible transcription/summary clients (MIT): Anarlog `src/data/provider-transcription.ts` (depends on Rust bridge), `provider-summary.ts`, `summarize.ts`. [link](https://github.com/fastrepl/anarlog/tree/main/apps/mobile/src/data)
- OpenWhispr (MIT): `src/services/transcription/LocalWhisperService.ts` (on-device whisper.rn), `src/lib/noteSearch.ts`, `src/lib/meetingRecovery.ts`, `modules/background-uploader` (iOS). [link](https://github.com/OpenWhispr/openwhispr/tree/main/openwhispr-mobile)
- ASR worker (MIT): Chronicle `extras/asr-services/providers/faster_whisper/`. [link](https://github.com/SimpleOpenSoftware/chronicle/tree/main/extras/asr-services/providers/faster_whisper)
- MCP (MIT): [speakr-mcp](https://github.com/jjsmackay/speakr-mcp) tool shapes (search, get, paged transcript, small results); Anarlog [mcp.rs](https://github.com/fastrepl/anarlog/blob/main/crates/api-cloud/src/mcp.rs) pagination and OAuth/API-key split (Rust).
- Omi (MIT): foreground-service handling in `app/android/.../fgs/ForegroundStartContract.kt`; MCP OAuth and cursor design in `backend/utils/mcp_server/`. [link](https://github.com/BasedHardware/omi/tree/main/backend/utils/mcp_server)
- Prompts: action-item/summary prompts were not inspected.

### Inferences
- For 48 hours: Expo app using `expo-audio` with `enableBackgroundRecording` (the approach both Anarlog and OpenWhispr use), own small API with Postgres (user_id + workspace_id on every row), faster-whisper worker, own 4-tool read-only MCP.

### Gaps
- Whether lifted modules compile outside their monorepos was not tested.
