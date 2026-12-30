# MEMORA AI

Records or uploads conversations, turns them into searchable memories, and answers questions with the transcript lines that prove it. All AI runs locally.

| Folder | What it is |
|---|---|
| `backend/` | API, background worker and MCP server (TypeScript, Node 24) |
| `transcriber/` | Local speech-to-text (faster-whisper) |
| `backend/migrations/` | PostgreSQL + pgvector schema, with row-level security per user |

## Run it

Needs Docker, Node 24, [uv](https://docs.astral.sh/uv/), [Ollama](https://ollama.com) and an NVIDIA GPU with 4 GB (or set `WHISPER_DEVICE=cpu`).

```bash
ollama pull qwen3:4b-instruct && ollama pull embeddinggemma
./scripts/init-env.sh            # random local passwords in .env
docker compose up -d --wait
cd backend && npm ci && npm run migrate && npm test
npm start                        # API and MCP server on 127.0.0.1:8080
npm run worker                   # second terminal
../transcriber/run.sh            # third terminal
```

The MCP endpoint is `<PUBLIC_URL>/mcp`. It uses OAuth sign-in and is read-only: `search`, `summary_search`, `todo_search`, `fetch`.
