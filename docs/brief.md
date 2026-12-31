# MEMORA AI — Deep Technical Research, Open-Source Discovery & 48-Hour Implementation Plan

Act as a **Principal AI Engineer, Mobile Architect, Open-Source Researcher, and Technical Product Lead**.

We have been assigned to build MEMORA AI, a complete AI-powered personal and business memory application, within a strict 48-hour hackathon.

Your task is to conduct deep technical research across the internet, GitHub, Hugging Face, academic papers, and open-source communities, then produce a realistic technical architecture and implementation plan.

**Do not start coding yet. First, complete the research and planning phase.**

## 1. Understand the Product Requirements

MEMORA AI should provide the core functionality of TwinMind.

The application must support:

- iOS and Android.
- Recording conversations and meetings with user consent.
- Background audio capture where supported by the operating system.
- Transcription of recorded conversations.
- Uploading existing audio recordings.
- Automatic summaries, decisions, and follow-up extraction.
- AI chat that answers questions using actual recorded memories.
- Automatic task and commitment extraction.
- Global search across conversations and transcripts.
- Proactive suggestions based on stored memories.
- Separate Personal and Business workspaces.
- Privacy-first data handling.
- Delete audio after successful transcription by default.

It must also include a working, authenticated, read-only MCP server with these tools:

1. `search` — Search notes and transcripts.
2. `summary_search` — Search session summaries.
3. `todo_search` — Search extracted tasks and commitments.
4. `fetch` — Retrieve the complete content of a specific session.

Every user must only access their own data and workspaces.

## 2. CRITICAL: Zero Additional Cost

This is a non-negotiable requirement.

We cannot introduce any new paid services, subscriptions, APIs, models, infrastructure, or usage-based costs.

Allowed:
- Open-source AI models.
- Self-hosted models.
- Local inference.
- Existing company-paid infrastructure and services.
- Existing company API subscriptions, provided no additional cost is incurred.
- Free tiers, provided they are sufficient and do not create future paid obligations.

Do not recommend a solution simply because it is technically good.

Every recommendation must be evaluated against the zero-additional-cost requirement.

Clearly distinguish between:
- Completely free and open source.
- Free to self-host but requiring computing resources.
- Free-tier services with usage limitations.
- Existing paid services that we may already have access to.
- Solutions that require additional payment and therefore must be excluded.

Never assume we have access to a particular API or subscription. Identify what needs confirmation.

## 3. Most Important Research: Arabic + English Transcription

This is one of the most important technical decisions.

We need a transcription solution that can accurately understand conversations where people naturally switch between Egyptian Arabic and English in the SAME sentence.

Example:

"بص يا باشا، we need to finish the dashboard قبل يوم الخميس، and send the report للعميل."

The system must preserve this language switching rather than translating everything into Arabic or English.

Research and compare the best available open-source transcription models.

Investigate at least:

- OpenAI Whisper.
- Whisper Large V3.
- Whisper Large V3 Turbo.
- faster-whisper.
- whisper.cpp.
- Hugging Face Whisper implementations.
- NVIDIA Canary and other relevant multilingual ASR models.
- Meta SeamlessM4T where appropriate.
- Any newer or better open-source Arabic-English speech recognition models.

Do not limit your research to this list.

### Evaluate each model on:

1. Egyptian Arabic accuracy.
2. Modern Standard Arabic accuracy.
3. English accuracy.
4. Arabic-English code-switching accuracy.
5. Ability to preserve English technical terms inside Arabic sentences.
6. Punctuation and sentence segmentation.
7. Speaker diarization or compatibility with separate diarization models.
8. Word-level timestamps.
9. Processing speed.
10. CPU versus GPU requirements.
11. RAM and VRAM requirements.
12. Model size and deployment complexity.
13. Commercial usage and redistribution license.
14. Ability to run locally without external APIs.
15. Compatibility with mobile devices, directly or through a backend.

### Specific questions you MUST answer:

- Which model is best for Egyptian Arabic mixed with English?
- Which model performs best when both languages appear in the same sentence?
- Does automatic language detection correctly handle code-switching?
- Should we use automatic language detection or disable it?
- Can we improve accuracy through preprocessing or decoding settings?
- Is a separate language identification model useful?
- Would a two-stage pipeline improve results?
- Is speaker diarization necessary, and which open-source solution is best?
- Can we achieve acceptable transcription quality on CPU without expensive GPU infrastructure?

Do not rely only on model descriptions or benchmark claims. Find actual evaluations, GitHub issues, discussions, and independent tests involving Arabic and code-switching.

### Research these additional components:

- WhisperX.
- pyannote.audio.
- Silero VAD.
- WebRTC VAD.
- Other relevant open-source voice activity detection and diarization solutions.

Determine which components can work together in a practical pipeline.

## 4. Search GitHub for Existing Complete Applications

This is extremely important.

Before proposing that we build everything ourselves, search GitHub for existing open-source projects that already implement some or most of TwinMind's functionality.

Search for projects in these categories:

- Open-source AI memory assistants.
- AI meeting assistants.
- Personal memory applications.
- Meeting recording and transcription apps.
- Voice-first AI assistants.
- AI second-brain applications.
- Conversational memory systems.
- Open-source alternatives to TwinMind.
- Open-source alternatives to Limitless AI.
- Applications with MCP integration.

Look for projects that include:

- Mobile applications.
- Audio recording.
- Background recording.
- Transcription.
- AI summaries.
- Searchable conversation history.
- RAG or memory retrieval.
- Task extraction.
- User authentication.
- Workspace separation.
- MCP servers.

### For every promising GitHub project, provide:

1. Project name and GitHub URL.
2. Number of stars and recent activity, if available.
3. Last meaningful commit.
4. Programming language and technology stack.
5. Supported platforms.
6. Features already implemented.
7. Missing features compared with MEMORA AI.
8. Architecture and database choices.
9. AI models and APIs used.
10. Whether it can operate without paid APIs.
11. License and commercial-use restrictions.
12. How difficult it would be to adapt within 48 hours.

**Most importantly: identify whether there is an existing project we can fork and customize instead of building from scratch.**

Do not confuse a demo, abandoned repository, or frontend template with a complete working product.

## 5. Research MCP Integration

Find existing open-source MCP servers and implementations for:

- Searching transcripts.
- Searching summaries.
- Searching tasks and todos.
- Fetching full conversation sessions.
- User authentication.
- Per-user data isolation.

Investigate whether we can reuse an existing MCP server or adapt one.

Recommend the simplest secure implementation compatible with Claude and other MCP clients.

Evaluate:
- Streamable HTTP transport.
- Authentication and token management.
- Workspace-level access controls.
- Read-only permissions.
- Data isolation.
- Deployment requirements.

The four required tools must work in a real live connection, not just appear in documentation.

## 6. Research the Best Technical Stack

Compare practical options for:

### Mobile
- React Native + Expo.
- React Native without Expo.
- Flutter.
- Native Swift and Kotlin.

Pay special attention to background recording limitations on iOS and Android.

Do not assume that a mobile application can continuously record in the background without OS restrictions, permissions, user consent, or special implementation.

Determine what is realistically possible on both platforms within 48 hours.

### Backend
Evaluate:
- Existing company infrastructure.
- Node.js / TypeScript.
- Python / FastAPI.
- PostgreSQL.
- SQLite.
- Existing open-source backend solutions.

### AI and Memory
Investigate:
- RAG.
- Vector databases.
- PostgreSQL + pgvector.
- Embeddings.
- Semantic search.
- Hybrid search.
- Memory extraction.
- Context retrieval.
- Hallucination prevention.

Determine which components can be reused from existing open-source projects.

## 7. Build a Comparison Matrix

Create a comparison table for all major candidates.

For transcription, include:

| Model | Egyptian Arabic | English | Code Switching | CPU Support | GPU Needed | License | Cost |

For existing applications, include:

| Project | GitHub | Mobile | Recording | Transcription | AI Memory | MCP | Reuse Difficulty |

For the overall architecture, compare at least three approaches:

1. Fork an existing complete project.
2. Combine multiple open-source projects.
3. Build a custom application using existing libraries and models.

Score each approach based on:
- Implementation speed.
- Feature completeness.
- Reliability.
- Security.
- Zero-cost compliance.
- Long-term maintainability.

## 8. Deliver a Concrete 48-Hour Execution Plan

After research, create a realistic implementation plan.

We have four teams working simultaneously, so divide the work into four independent workstreams with clearly defined deliverables.

The plan must cover:

### Phase 1 — First 12 Hours
- Repository and architecture setup.
- Mobile application foundation.
- Backend and authentication.
- Recording and audio upload.
- First working transcription pipeline.

### Phase 2 — Hours 12–24
- Transcription improvements.
- Summaries and action items.
- Database and memory storage.
- Search and retrieval.
- Personal and Business workspaces.

### Phase 3 — Hours 24–36
- AI chat with grounded memory.
- MCP server.
- Authentication and data isolation.
- Privacy and consent flows.
- Mobile UX improvements.

### Phase 4 — Hours 36–48
- End-to-end integration.
- Testing.
- Security checks.
- Production builds for iOS and Android.
- Privacy policy and terms.
- Documentation.
- Final demonstration.

Identify dependencies between teams and integration risks.

Provide specific acceptance criteria for every workstream.

## 9. Mandatory Security and Privacy Research

The application must not expose one user's memories to another user.

Investigate:
- Authentication.
- Authorization.
- Workspace isolation.
- MCP authorization.
- Secure token storage.
- Encryption in transit and at rest.
- Audio deletion after transcription.
- Recording consent.
- Data retention.
- Secure file uploads.

Identify the critical security risks and how to prevent them.

## 10. Final Deliverables

Produce a detailed technical research document with the following sections:

1. Executive Summary.
2. Best Open-Source Transcription Model.
3. Arabic-English Code-Switching Evaluation.
4. Best Existing GitHub Projects.
5. Recommended Existing Project to Fork, if one exists.
6. Recommended Mobile Stack.
7. Recommended Backend Architecture.
8. Recommended AI Memory and RAG Architecture.
9. Recommended MCP Implementation.
10. Zero-Cost Verification.
11. Security and Privacy Architecture.
12. Architecture Diagram.
13. Database Schema Proposal.
14. Four-Team Responsibility Matrix.
15. Detailed 48-Hour Timeline.
16. Technical Risks and Mitigations.
17. End-to-End Acceptance Tests.
18. Final Recommended Architecture.

### Research Quality Requirements

- Search GitHub directly, not just Google results.
- Inspect actual repository source code and README files.
- Check licenses.
- Check whether repositories are maintained.
- Verify that projects actually support the features claimed.
- Include direct links to repositories, models, documentation, and benchmarks.
- Cite evidence for important technical claims.
- Do not invent benchmarks or performance numbers.
- Clearly label anything that could not be independently verified.

### Final Decision

At the end, give us a direct answer to these five questions:

1. What is the best open-source transcription model for Egyptian Arabic + English code-switching?
2. Is there an existing open-source application close enough to TwinMind that we should fork it?
3. What is the fastest reliable architecture we can deliver in 48 hours?
4. Which components should we reuse rather than build ourselves?
5. What are the biggest technical risks that could prevent us from winning?

**Your objective is not to propose the most sophisticated architecture. Your objective is to identify the fastest, most reliable, zero-additional-cost path to delivering a complete, production-ready MEMORA AI application within 48 hours.**

Do not start implementation until the research, architecture, and execution plan are documented and the zero-cost constraints are verified.
