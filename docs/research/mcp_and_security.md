# Remote read-only MCP server, per-user isolation, and security/privacy controls (checked 30 December 2026)

Reading guide: "Cited Findings" come from pages opened on 30 Dec 2026 unless tagged **[search summary only]** (page not opened, treat as UNVERIFIED). Code and SQL under "Inferences" are engineering sketches that were **not run**.

## 0. Recommended stack (the short answer)

### Takeaway
Ship in two steps. Step 1 (hours): Streamable HTTP server with hashed per-user personal access tokens (PATs) sent as a request header, which Claude now supports on all plans. Step 2: add OAuth, using Better Auth `mcp()` if the backend is TypeScript, or FastMCP 4 `OAuthProxy`/`GoogleProvider` + `MultiAuth` if it is Python. Enforce isolation in Postgres with row-level security (RLS) under a SELECT-only, non-owner role.

### Cited Findings
- Static request headers are a supported auth type for custom connectors on Free, Pro, Max, Ultra, Team and Enterprise — [Claude auth docs](https://claude.com/docs/connectors/building/authentication)
- On Team/Enterprise every member shares the one key, so a static key must not be used to identify the user; use OAuth for per-user identity — [Claude auth docs](https://claude.com/docs/connectors/building/authentication)

### Inferences
- PATs give correct per-user isolation only where each user adds their own connector (Free/Pro/Max/Ultra, Claude Code). For Team/Enterprise and ChatGPT, OAuth is required.
- Do not build an authorization server by hand, and do not stand up Keycloak for a few-hour build.
- Sketch of step 1 (FastMCP; check import paths and `AccessToken` fields against the installed version):

```python
import hashlib
from fastmcp import FastMCP
from fastmcp.server.auth import TokenVerifier, AccessToken


class PATVerifier(TokenVerifier):
    async def verify_token(self, token: str):
        h = hashlib.sha256(token.encode()).hexdigest()
        row = await db_lookup_pat(h)  # SECURITY DEFINER function; checks expiry/revocation
        if row is None:
            return None
        return AccessToken(
            token=token,
            client_id=str(row.user_id),
            scopes=["memora:read"],
            claims={"sub": str(row.user_id)},
        )


mcp = FastMCP("memory", auth=PATVerifier())
# each tool: user_id from the verified token ONLY, never from tool arguments
```
- PAT rules: 256-bit random, shown once, only the SHA-256 stored, recognisable prefix (for secret scanning), expiry, per-token revoke, `last_used_at`.

### Gaps
- No build or connection test was run. Which backend language the team uses was not given.

## 1. MCP authorization spec and what Claude actually supports

### Takeaway
The current spec revision is **2026-07-28**; it makes CIMD preferred and DCR deprecated. Claude's docs say its OAuth client follows the 2025-03-26 / 06-18 / 11-25 authorization revisions, supports CIMD and DCR, static headers, and no-auth.

### Cited Findings (spec)
- Authorization is optional; HTTP servers that support it SHOULD conform. Servers MUST implement RFC 9728 protected resource metadata; authorization servers MUST implement OAuth 2.1 and offer RFC 8414 or OIDC discovery — [Spec: authorization](https://modelcontextprotocol.io/specification/latest/basic/authorization)
- Clients MUST send the RFC 8707 `resource` parameter; servers MUST validate the token audience, MUST NOT accept or pass through other tokens, MUST return 401 for invalid/expired and 403 `insufficient_scope` for missing scope. Tokens never in the query string — [same](https://modelcontextprotocol.io/specification/latest/basic/authorization)
- AS and clients SHOULD support CIMD; DCR is MAY and deprecated; AS SHOULD send `iss` (RFC 9207) — [same](https://modelcontextprotocol.io/specification/latest/basic/authorization)
- Client registration priority: pre-registered, then CIMD (if `client_id_metadata_document_supported`), then DCR, then ask the user. DCR stays at least 12 months — [Spec: client registration](https://modelcontextprotocol.io/specification/2026-07-28/basic/authorization/client-registration)
- PKCE: Claude sends S256 on every authorization request; the AS must support and advertise it — [Claude auth docs](https://claude.com/docs/connectors/building/authentication)

### Cited Findings (Claude)
- Types: `oauth_dcr`, `oauth_cimd` (both default), `oauth_anthropic_creds`, `custom_connection` (contact Anthropic), `static_headers`, `none`. Machine-to-machine `client_credentials` not supported — [Claude auth docs](https://claude.com/docs/connectors/building/authentication)
- Claude follows the 2025-03-26, 2025-06-18 and 2025-11-25 authorization specs; transport: Streamable HTTP (legacy SSE deprecating); resource subscriptions and sampling unsupported — [Build an MCP server](https://claude.com/docs/connectors/building/index.md)
- Limits: tool result ~150,000 characters and 240 s per call on claude.ai/Desktop; Claude Code 25,000 tokens (`MAX_MCP_OUTPUT_TOKENS`) — [same](https://claude.com/docs/connectors/building/index.md)
- Callback URL for web, Desktop, mobile, Cowork: `https://claude.ai/api/mcp/auth_callback`. Claude Code: loopback on a varying port; accept `http://localhost/callback` and `http://127.0.0.1/callback` ignoring port — [Claude auth docs](https://claude.com/docs/connectors/building/authentication)
- CIMD is normally chosen only when AS metadata has both `client_id_metadata_document_supported: true` and `"none"` in `token_endpoint_auth_methods_supported` — [same](https://claude.com/docs/connectors/building/authentication)
- Stricter than spec: a real 401 is needed to start sign-in; only the first `authorization_servers` entry is used; `resource` in the metadata must equal the URL the user types; discovery/registration/token must answer in 10 s (refresh 30 s); `/token` must accept form encoding; rotate refresh tokens; return `invalid_grant` — [same](https://claude.com/docs/connectors/building/authentication)
- Plans: all; Free is limited to one custom connector; on Team/Enterprise an Owner adds it — [Help center](https://support.claude.com/en/articles/11175166-get-started-with-custom-connectors-using-remote-mcp)
- Dialog: choose "API key" and "Send as: Authorization: Bearer"; up to four headers; custom header names need Anthropic approval; `Authorization` cannot be a custom header on an OAuth connection; auth settings cannot be edited after adding (remove and re-add) — [Add unlisted connector](https://claude.com/docs/connectors/custom/add-unlisted)
- Connections come from Anthropic's cloud for claude.ai, Desktop, Cowork and mobile; public internet, **port 443 only** — [Help center](https://support.claude.com/en/articles/11175166-get-started-with-custom-connectors-using-remote-mcp)
- Outbound ranges: `160.79.104.0/21` and `153.61.208.0/20`; shared by all customers, so not an access control — [IP addresses](https://platform.claude.com/docs/en/api/ip-addresses)
- Common failures: WAF/bot rules blocking Anthropic, IPv6-only DNS (connectors are IPv4), redirect to another host drops `Authorization`, audience/issuer mismatch, discovery 404 — [Troubleshooting](https://claude.com/docs/connectors/building/troubleshooting)
- Claude Code: `claude mcp add --transport http name https://host/mcp --header "Authorization: Bearer TOKEN"`; OAuth via `/mcp`; claude.ai connectors appear in Claude Code automatically — [Claude Code MCP](https://code.claude.com/docs/en/mcp)
- Bug: configured request headers were not sent and Claude started OAuth instead (opened 19 Jul 2026); closed as fixed 24 Dec 2026, re-add the connector; no reporter confirmation visible — [claude-ai-mcp #644](https://github.com/anthropics/claude-ai-mcp/issues/644)
- Claude's docs: tunnel testing is fine; keep auth on. The TS `createMcpExpressApp()` rejects unknown `Host` headers until `allowedHosts` is set — [Test your connector](https://claude.com/docs/connectors/building/testing)

### Inferences
- **Live connection checklist:** public HTTPS on 443, IPv4 A record, no cross-host redirect; POST `/mcp` answers both protocol eras; either request-header PAT or 401 + `WWW-Authenticate: Bearer resource_metadata="https://host/.well-known/oauth-protected-resource/mcp"` (absolute URL) + PRM + AS metadata with S256, CIMD and/or `registration_endpoint`; both Claude callbacks allowed; WAF lets Anthropic ranges through; every tool has `readOnlyHint` and `destructiveHint`.
- For a PAT-only server, serving no OAuth discovery metadata avoids Claude trying OAuth.
- Add the connector on web or desktop, then use it on mobile.

### Gaps
- Whether a custom connector can be *added* from the mobile app: not stated on pages read.
- Some older third-party posts call request headers a limited beta; the official pages opened say all plans. Verify in the team's own account first.
- Several user-reported issues describe Claude completing OAuth but never sending the bearer token **[search summary only]**: [#1094](https://github.com/anthropics/claude-ai-mcp/issues/1094), [#155](https://github.com/anthropics/claude-ai-mcp/issues/155). Current status unknown.

## 2. Streamable HTTP and SDK status

### Takeaway
2026-07-28 is stateless (no initialize, no `Mcp-Session-Id`, no GET stream). Since Claude's auth client still cites 2025 revisions, use an SDK that serves both eras from one endpoint; FastMCP 4 has the least code.

### Cited Findings
- 2026-07-28 removed protocol sessions and the GET stream; one POST endpoint; response is JSON or per-request SSE; requests carry `MCP-Protocol-Version`, `Mcp-Method`, `Mcp-Name` headers that must match the body. Servers MUST validate `Origin` (403 if present and invalid). SSE resumability removed; send `X-Accel-Buffering: no` on SSE — [Spec: Streamable HTTP](https://modelcontextprotocol.io/specification/2026-07-28/basic/transports/streamable-http)
- Python SDK v2: `FastMCP` class renamed `MCPServer`; the same `streamable_http_app()` serves 2025-era and 2026-era clients with no flag; 2025-era clients still open sessions and need stickiness when scaled out — [Python SDK: what's new](https://py.sdk.modelcontextprotocol.io/whats-new/)
- Versions from package registries: `mcp` 2.4.1 (23 Dec 2026, Python ≥3.11) — [PyPI](https://pypi.org/project/mcp/); `fastmcp` 4.2.12 (28 Dec 2026, Apache-2.0, ≥3.11) — [PyPI](https://pypi.org/pypi/fastmcp/json); `@modelcontextprotocol/server` 2.6.0 (17 Dec 2026, Apache-2.0) — [npm](https://registry.npmjs.org/@modelcontextprotocol/server)
- Licences (LICENSE files): python-sdk MIT; typescript-sdk in MIT→Apache-2.0 transition; FastMCP Apache-2.0 — [python-sdk](https://github.com/modelcontextprotocol/python-sdk), [typescript-sdk](https://github.com/modelcontextprotocol/typescript-sdk), [fastmcp](https://github.com/PrefectHQ/fastmcp)
- FastMCP auth types: TokenVerifier/JWTVerifier, RemoteAuthProvider (for IdPs with DCR), OAuthProxy (for Google, GitHub, Azure...), full OAuthProvider (discouraged), MultiAuth (3.1+) — [FastMCP auth](https://gofastmcp.com/docs/servers/auth/authentication)
- `StaticTokenVerifier` stores plaintext tokens, development only — [Token verification](https://gofastmcp.com/docs/servers/auth/token-verification)

### Inferences
- Make all four tools pure request/response, return JSON, keep no server state; then stateless mode is free.
- Python: FastMCP 4 (least code, includes OAuth). TypeScript: SDK v2 `createMcpHandler` + `@better-auth/mcp`. Do not set `legacy: "reject"` (Better Auth's sample does) if Claude may still speak a 2025 version.

### Gaps
- Which protocol version Claude sends today on the wire was not found.
- FastMCP's own stateless flags and dual-era behaviour were not verified from its docs; test with MCP Inspector.

## 3. Ready-made free authorization pieces

### Takeaway
Best fits: Better Auth `mcp()` (TS) and FastMCP OAuthProxy (Python). Supabase works only via DCR; Keycloak's MCP features are experimental.

### Cited Findings
| Piece | Licence (LICENSE file) | DCR / CIMD for Claude | Notes and known issues |
|---|---|---|---|
| Better Auth `@better-auth/mcp` 1.7.32 | MIT | CIMD via `@better-auth/cimd`; DCR opt-in | [docs](https://better-auth.com/docs/plugins/mcp), [npm](https://registry.npmjs.org/@better-auth/mcp) |
| FastMCP OAuthProxy | Apache-2.0 | CIMD on by default; DCR facade | [docs](https://gofastmcp.com/docs/servers/auth/oauth-proxy) |
| Keycloak | Apache-2.0 | DCR yes; CIMD and resource indicators experimental | [guide](https://www.keycloak.org/securing-apps/mcp-authz-server) |
| Supabase Auth OAuth server | MIT | DCR yes (dashboard toggle); CIMD not yet | [docs](https://supabase.com/docs/guides/auth/oauth-server/mcp-authentication) |
| Ory Hydra | Apache-2.0 | DCR off by default | [Ory guide](https://www.ory.com/docs/guides/mcp/hydra-oauth) **[search summary only]** |
| authentik | Mixed (parts under other licences) | DCR reported not shipped | [Zuplo table](https://zuplo.com/learn/mcp/compatibility/identity-providers) **[search summary only]** |
| Logto | MPL-2.0 | not researched | [repo](https://github.com/logto-io/logto) |

- Better Auth: `mcp()` replaces `oauthProvider()`; `resource` becomes the token `aud`; `requireMcpAuth` checks signature, issuer, audience, expiry and returns the RFC 9728 challenge; DCR needs `allowDynamicClientRegistration` and `allowUnauthenticatedClientRegistration`; needs your login and consent pages; `disabledPaths: ["/token"]` and `jwt({disableSettingJwtHeader:true})` — [Better Auth MCP](https://better-auth.com/docs/plugins/mcp)
- Better Auth bug: DCR rejected Claude because of an extra unsupported grant type; closed, fix released in 1.7.10 — [#11081](https://github.com/better-auth/better-auth/issues/11081). Use ≥1.7.10.
- FastMCP OAuthProxy: consent on by default; restrict `allowed_client_redirect_uris`; production requires an explicit `jwt_signing_key` and shared encrypted `client_storage` (e.g. Redis); default is encrypted disk — [OAuth proxy](https://gofastmcp.com/docs/servers/auth/oauth-proxy)
- Keycloak: MCP 2025-06-18 and later rated "Experimental"; without resource indicators you add an Audience mapper; Claude Code and Claude Desktop client policies conflict; ChatGPT CIMD not supported — [Keycloak guide](https://www.keycloak.org/securing-apps/mcp-authz-server)
- Supabase: open request for CIMD (#2850, open, linked PR open); reports that DCR creates duplicate clients and that a 10/hour per-IP DCR rate limit is shared across users of the same platform — [supabase/auth #2850](https://github.com/supabase/auth/issues/2850)
- Supabase reports of `aud: "authenticated"` tokens and Claude connect failures **[search summary only]**: [claude-ai-mcp #1301](https://github.com/anthropics/claude-ai-mcp/issues/1301), [#155](https://github.com/anthropics/claude-ai-mcp/issues/155)
- Supabase Free: 500 MB DB, 50,000 MAU, 1 GB storage, 50 MB max file, **paused after one week idle**, 2 active projects — [pricing](https://supabase.com/pricing) (30 Dec 2026)
- Confused deputy: an MCP proxy using a static upstream client with DCR MUST get per-client consent before forwarding; exact redirect-URI match; CIMD fetching needs SSRF protection; localhost redirects can be impersonated — [MCP security best practices](https://modelcontextprotocol.io/docs/tutorials/security/security_best_practices)

### Inferences
- Do not enable DCR unless a target client needs it; if enabled, rate-limit `/register` and expire unused clients.
- If Supabase is already the backend: validate that the token `aud` can be bound to the MCP URL before relying on it, because the spec and Claude expect audience binding.

### Gaps
- Effort in hours for each product: no source. Authentik, Logto and Hydra were not tested or read in primary docs.

## 4. Existing open-source servers and the ChatGPT search/fetch contract

### Takeaway
No project found matches the four-tool, multi-user shape closely enough to drop in; write the four tools (~200 lines) and borrow patterns from Vexa and Meeting-Ops (both Apache-2.0). One `search`/`fetch` schema can serve Claude and ChatGPT.

### Cited Findings (from shallow clones, not run)
- **Meeting-Ops** (Apache-2.0, last commit 13 Nov 2026): FastMCP app; hosted Streamable HTTP with `Bearer mops_pat_...` PATs or Keycloak tokens, Origin check, PRM routes (`backend/api/mcp_http.py`); tools include `search_meetings`, `list_meetings`, `get_meeting_details`, `get_meeting_transcript`, plus write/confirm tools. No `ROW LEVEL SECURITY` found in `backend/` — [repo](https://github.com/Unicorn-Commander/Meeting-Ops)
- **Vexa** (Apache-2.0, 27 Dec 2026): own OAuth authorization server for MCP (PKCE, PRM, DCR, CIMD with SSRF limits, exact Claude and ChatGPT redirect list, loopback) in `brain/core/api/mcp/`; read-only annotations helper in `meetings/clients/mcp/vexa_mcp/annotations.py`. Tied to its Google sign-in — [repo](https://github.com/Vexa-ai/vexa)
- **meetily-mcp** (MIT, 28 Nov 2026): local stdio, reads one user's SQLite with `LIKE` search; not multi-user or remote — [repo](https://github.com/yepashkov/meetily-mcp)
- **CatchM** (MIT, 11 Dec 2026): desktop app with local MCP tools; not a remote multi-user server — [repo](https://github.com/spacingmind/catchm)
- ChatGPT company-knowledge/deep-research contract: `search(query: string)` returns `{results:[{id,title,url}]}`; `fetch(id: string)` returns `{id,title,text,url,metadata?}`; return as `structuredContent` **and** JSON text in `content`; declare `outputSchema`; citations need non-empty `url` — [OpenAI MCP](https://developers.openai.com/api/docs/mcp)
- ChatGPT custom servers: auth is OAuth, none, or mixed (no API-key header option listed); CIMD or DCR; `readOnlyHint` respected, tools without it treated as writes; other custom servers need not have search/fetch — [OpenAI developer mode](https://developers.openai.com/api/docs/guides/developer-mode)
- MCP tools: `structuredContent` should also be serialised into text; annotations are untrusted unless the server is trusted; servers MUST validate inputs, enforce access control, rate-limit, sanitise outputs — [Spec: tools](https://modelcontextprotocol.io/specification/2026-07-28/server/tools)

### Inferences
- Tool contract:
  - `search(query, workspace_id?, limit?)` → `{results:[{id,title,url,snippet,date}]}` (only `query` required)
  - `summary_search(query?, from?, to?, workspace_id?, limit?, cursor?)` → same items with `summary`; no query = newest first
  - `todo_search(query?, status?, from?, to?, workspace_id?, limit?)` → `{results:[{id,title,url,owner,due,status,session_id}]}`
  - `fetch(id, cursor?)` → `{id,title,text,url,metadata}`; paginate transcripts to stay under ~25,000 tokens per page (Claude Code limit)
- Use opaque typed ids (`session_<uuid>`, `todo_<uuid>`) and re-check ownership on every `fetch`. `url` = an authenticated app deep link, never a public share link.
- All tools: `readOnlyHint:true, destructiveHint:false, idempotentHint:true, openWorldHint:false`.
- ChatGPT therefore needs the OAuth step; PATs alone will not connect it.

### Gaps
- ChatGPT plan eligibility: third-party pages disagree; UNVERIFIED. ChatGPT redirect URI is taken from Vexa's source (`https://chatgpt.com/connector_platform_oauth_redirect`), not from OpenAI docs.

## 5. Read-only and Postgres row-level security

### Takeaway
Enforce read-only in the database (grants) and isolation with `FORCE ROW LEVEL SECURITY` for a non-owner, non-BYPASSRLS role, setting identity with `set_config(..., true)` inside each transaction. Annotations and scopes are not enforcement.

### Cited Findings
- Owners bypass RLS unless `FORCE ROW LEVEL SECURITY`; superusers and BYPASSRLS roles always bypass; RLS with no policy denies all; `WITH CHECK` defaults to `USING`; permissive policies OR together, restrictive AND; FK/unique checks bypass RLS (covert channel); policies with sub-selects can race under READ COMMITTED (mitigations include a `SECURITY DEFINER` function) — [PostgreSQL RLS](https://www.postgresql.org/docs/current/ddl-rowsecurity.html)
- Views check access and apply RLS as the **view owner** unless `security_invoker = true` — [CREATE VIEW](https://www.postgresql.org/docs/current/sql-createview.html)
- `set_config(name,value,true)` lasts only for the current transaction (outside a transaction block: one statement); `current_setting(name,true)` returns NULL if missing; `false` persists for the session — [Admin functions](https://www.postgresql.org/docs/current/functions-admin.html)
- PgBouncer transaction pooling is incompatible with session `SET/RESET` — [PgBouncer features](https://www.pgbouncer.org/features.html)

### Inferences
```sql
CREATE ROLE mcp_ro LOGIN NOSUPERUSER NOBYPASSRLS NOCREATEDB NOCREATEROLE;
ALTER ROLE mcp_ro SET default_transaction_read_only = on;  -- belt only; grants are the control
ALTER ROLE mcp_ro SET statement_timeout = '10s';
GRANT USAGE ON SCHEMA app TO mcp_ro;
GRANT SELECT ON app.sessions, app.transcript_segments, app.todos, app.workspace_members TO mcp_ro;

ALTER TABLE app.workspace_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE app.workspace_members FORCE ROW LEVEL SECURITY;
CREATE POLICY own_membership ON app.workspace_members FOR SELECT TO mcp_ro
  USING (user_id = nullif(current_setting('app.user_id', true), '')::uuid);

-- repeat for sessions, transcript_segments, todos, embeddings
ALTER TABLE app.sessions ENABLE ROW LEVEL SECURITY;
ALTER TABLE app.sessions FORCE ROW LEVEL SECURITY;
CREATE POLICY member_read ON app.sessions FOR SELECT TO mcp_ro
  USING (workspace_id IN (SELECT workspace_id FROM app.workspace_members));

-- every tool call
BEGIN READ ONLY;
SELECT set_config('app.user_id', $1, true);   -- from the verified token only
-- queries
COMMIT;
```
- If a "personal within shared workspace" notion exists, add `owner_id`/visibility to the policy.
- Common mistakes: connecting as `postgres`/owner/service-role key; `ENABLE` without `FORCE`; session-level `SET` with a pooler (leaks identity to the next request); setting config outside an explicit transaction (silently empty); new table without a policy or grant review; views or `SECURITY DEFINER` search functions that bypass RLS; separate vector/search index or cache not filtered by user; cache keys without user id; taking `user_id`/`workspace_id` from tool arguments; error messages that differ between "not yours" and "not found".
- The `nullif(...,'')` guards against the setting being an empty string on a reused connection (general Postgres behaviour; UNVERIFIED on a doc page here).
- PAT lookup happens before identity is known: expose it only as a narrow `SECURITY DEFINER` function (`lookup_pat(hash)`), with `search_path` pinned, not a table grant.
- **Release gate test:** two users, two workspaces; call all four tools with A's token using B's ids and terms; expect zero rows; run again through the pooler with concurrent requests.

### Gaps
- Performance of RLS with full-text/vector search was not researched.

## 6. Prompt injection through stored transcripts

### Takeaway
Read-only protects your database, not the user's other tools: anyone who speaks in a recorded meeting can plant text that reaches the model, which may then act through other connectors. Filtering is not a boundary.

### Cited Findings
- Treat all retrieved content and tool results as untrusted; labelling it as data does not enforce a boundary; filters are not a security boundary; block automatic outbound requests from rendered output (remote images, link previews); sanitise Markdown/HTML; test with injections planted in the external channel — [OWASP prompt injection cheat sheet](https://cheatsheetseries.owasp.org/cheatsheets/LLM_Prompt_Injection_Prevention_Cheat_Sheet.html)
- Clients should show inputs and keep a human in the loop; servers MUST sanitise outputs — [Spec: tools](https://modelcontextprotocol.io/specification/2026-07-28/server/tools)

### Inferences
- Server-side: return transcript text inside clearly delimited structured fields with speaker and timestamp; strip zero-width and Unicode tag characters; never put transcript text into tool names/descriptions; no URL-fetching or "send" tools on this server; cap result size and rate (limits bulk exfiltration with a stolen token); audit log (user, tool, ids, time; not content).
- App-side (the app's own summariser/task extractor is the other victim): no tools for the extraction model, schema-validated output, no remote images or auto-linked URLs in rendered summaries, user confirmation before any action on an extracted task.
- Tell users in docs: do not enable auto-approve for write tools of other connectors in the same chat.

### Gaps
- No OWASP page specific to read-only MCP servers was found.

## 7. Free HTTPS exposure

### Takeaway
With a domain already on Cloudflare: a named Cloudflare Tunnel. With a public server and domain: Caddy (end-to-end TLS, no third party reading traffic). Quick tunnels, ngrok free and Tailscale Personal are for demos at best.

### Cited Findings
- Cloudflare Zero Trust Free: $0, 50 users, includes tunnel app connectors — [plans](https://www.cloudflare.com/plans/zero-trust-services/) (30 Dec 2026); publishing an application requires a domain on Cloudflare — [Tunnel setup](https://developers.cloudflare.com/tunnel/setup/)
- Request body limit on Free/Pro zones: 100 MB (413 above) — [limits](https://developers.cloudflare.com/workers/platform/limits/). Proxy read timeout 125 s (524) — [connection limits](https://developers.cloudflare.com/fundamentals/reference/connection-limits/)
- Quick Tunnels: 200 in-flight requests, **no SSE**, random hostname, no uptime guarantee — [TryCloudflare](https://developers.cloudflare.com/cloudflare-one/networks/connectors/cloudflare-tunnel/do-more-with-tunnels/trycloudflare/)
- ngrok Free: 1 GB transfer out and 20,000 HTTP requests per month, 4,000 req/min, 3 endpoints, one fixed dev domain, browser interstitial on HTML — [free limits](https://ngrok.com/docs/pricing-limits/free-plan-limits) (30 Dec 2026)
- Tailscale Funnel: beta, ports 443/8443/10000, `*.ts.net` only, non-configurable bandwidth caps — [Funnel](https://tailscale.com/kb/1223/funnel); the free Personal plan is **non-commercial only** — [pricing](https://tailscale.com/pricing)
- Caddy: automatic certificates from Let's Encrypt/ZeroSSL; needs DNS pointing to the server and ports 80/443 (or DNS challenge) — [Automatic HTTPS](https://caddyserver.com/docs/automatic-https)

### Inferences
- Claude needs 443, so use Funnel only on 443. 125 s is below Claude's 240 s; irrelevant for these fast reads.
- Audio over ~100 MB through Cloudflare must be chunked.
- Cloudflare (or ngrok) terminates TLS and can see transcripts: list it as a processor; relevant to cross-border rules (section 9). Disable bot-fight/challenge rules on `/mcp` and OAuth paths.

### Gaps
- Numeric Funnel bandwidth cap and SSE behaviour of named tunnels/Funnel/ngrok: not found.

## 8. App security: tokens, upload, encryption, audio deletion, retention, account deletion

### Takeaway
Keychain/Keystore for tokens, private non-backed-up storage for audio, server-generated object names with size/type checks and resumable chunks, and audio deletion that is a tracked, retried and verified job.

### Cited Findings
- `expo-secure-store`: Android SharedPreferences encrypted via Keystore; iOS Keychain (`kSecClassGenericPassword`, may survive reinstall); default `WHEN_UNLOCKED`; `*_THIS_DEVICE_ONLY` options don't migrate; no enforced size limit but some iOS releases rejected >~2048 bytes; by default excluded from Android Auto Backup unless you supply your own backup config — [SecureStore](https://docs.expo.dev/versions/latest/sdk/securestore/)
- Android Auto Backup includes most app files by default (internal files, databases, shared prefs, external files) to Google Drive; `cacheDir` and `getNoBackupFilesDir()` are excluded; `allowBackup=false` may not stop device-to-device transfer on Android 12+ — [Auto Backup](https://developer.android.com/identity/data/autobackup)
- Upload controls: extension allowlist, don't trust Content-Type, check signatures, server-generated names, size limits, store outside webroot, authn/authz, malware scan where available, CSRF protection — [OWASP File Upload](https://cheatsheetseries.owasp.org/cheatsheets/File_Upload_Cheat_Sheet.html)
- tus is an open resumable upload protocol; `tusd` reference server is MIT — [protocol](https://tus.io/protocols/resumable-upload), [LICENSE](https://github.com/tus/tusd/blob/main/LICENSE.txt)

### Inferences
- Tokens: short-lived access token + rotating refresh token; "this device only" accessibility. For background recording/upload on a locked iPhone use `AFTER_FIRST_UNLOCK`, since `WHEN_UNLOCKED` items are unreadable then.
- Audio on device: no-backup/private directory; delete after the server acknowledges a stored transcript.
- Server: per-user quota, max duration, verify container by probing with a sandboxed ffmpeg run with resource limits; per-upload authorization on every chunk.
- Transit: TLS only, no cleartext exceptions. At rest: encrypted volume or provider encryption; encrypt backups; hash PATs; secrets outside the repo; no transcript text in logs, analytics or crash reports.
- **Verified audio deletion** (no authoritative source; design): state machine `uploaded → transcribed (transcript committed) → delete_requested → verified`; delete object, temp chunks, ffmpeg outputs, incomplete multipart uploads; verify with a follow-up HEAD/list returning not-found; record timestamp, size, hash (no audio); sweeper re-deletes anything older than N hours including failed transcriptions; turn object versioning off or expire versions; know backup retention. This proves logical deletion, not physical erasure on SSDs/provider media, so word the privacy notice accordingly. Also check the transcription provider's own retention.
- Retention: user-configurable transcript retention with a default; account deletion cascades to transcripts, summaries, todos, embeddings, files, PATs, OAuth grants, caches, and third-party processors; backups age out on a stated schedule.

### Gaps
- Cited iOS Data Protection / ATS primary pages were not opened.

## 9. Recording consent, Egypt PDPL, and store rules

### Takeaway
The PDPL covers voice data, demands explicit consent, a licence for sensitive data and for cross-border transfer; its grace period appears to have ended (about 1 Nov 2026). A lawyer is needed before processing real users' recordings. Treat recording as all-party consent.

### Cited Findings (Law 151/2020, unofficial English translation — [PDF](https://www.dpo-india.com/Resources/privacy_laws_in_africa_nations/data_protection_law_egypt_en_mbh.pdf))
- Personal data expressly includes **voice**. Sensitive data: psychological/mental/physical health, genetic, biometric, financial data, religious beliefs, political views, criminal records, and all children's data (Art. 1)
- No collection/processing without explicit consent or legal permission; rights include access, withdrawal, correction, deletion (Art. 2); purpose limitation and no retention beyond need (Art. 3)
- Breach: notify the Centre within 72 hours, data subjects within 3 days after that (Art. 7)
- Sensitive data: licence from the Centre plus explicit written consent; guardian consent for children (Art. 12)
- Cross-border transfer/storage/sharing: adequate protection **and** licence/permit (Art. 14; exceptions Art. 15)
- Penalties include EGP 500,000–5,000,000 and/or ≥3 months' imprisonment for unlawful sensitive-data processing or transfer (Arts. 41–42; check exact "and/or" wording in the Arabic text)

### Cited Findings (Executive Regulations — [CMS](https://cms.law/en/are/legal-updates/egypt-s-pdpl-executive-regulations-issued-one-year-compliance-countdown-begins), law-firm summary)
- Decree 816/2025 issued 1 Nov 2025, public 25 Dec 2025; strict reading: enforcement from 1 Nov 2026, with uncertainty whether the regulator may treat it as end-2026
- Controller/processor licences (usually 3 years; 90 working days review); DPO required for legal entities; transfers to foreign cloud need a licence; consent must be granular, affirmative, recorded, withdrawable; sensitive/children's consent written (Arabic-language for consent as summarised)

### Cited Findings (recording law) — all **[search summary only]**, the official/primary pages returned 403
- Penal Code Art. 309 bis: punishes eavesdropping, recording or transmitting conversations in a private place or by telephone without consent, detention up to one year; consent presumed for acts done during a meeting in view and hearing of attendees — [UNODC SHERLOC](https://sherloc.unodc.org/cld/en/legislation/egy/criminal_code/book_two_-_part_7/article_309_bis/article_309_bis.html?lng=en)
- Art. 309 bis A penalises disclosing/using such recordings; reported penalties differ between sources — [youm7](https://www.youm7.com/story/2021/9/7/%D8%AA%D8%B3%D8%AC%D9%8A%D9%84-%D8%A7%D9%84%D9%85%D9%83%D8%A7%D9%84%D9%85%D8%A7%D8%AA-%D8%A7%D9%84%D9%87%D8%A7%D8%AA%D9%81%D9%8A%D8%A9-%D9%88%D8%A5%D9%81%D8%B4%D8%A7%D8%A1-%D8%A7%D9%84%D8%A3%D8%B3%D8%B1%D8%A7%D8%B1-%D8%A3%D9%85%D8%A7%D9%85-%D8%A7%D9%84%D9%82%D8%A7%D9%86%D9%88%D9%86-%D8%A7%D9%84%D9%85%D8%B5%D8%B1%D9%89/5451956)
- Commercial sites say Egypt requires all-party consent; the statute summary speaks of "the victim's" consent, so that claim goes further than the text — [recordinglaw](https://www.recordinglaw.com/world-laws/world-recording-laws/egypt-recording-laws/)

### Cited Findings (stores)
- Apple 2.5.14: explicit consent and a clear visual/audible indicator while recording; 5.1.1(v): in-app account deletion; 5.1.2(i): disclose and get explicit permission before sharing personal data with third parties including third-party AI; 2.5.4: background modes only for intended purpose — [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/)
- Google Play: prominent in-app disclosure before the permission prompt, affirmative consent (back/tap-away doesn't count), modern encryption in transit, you are responsible for SDKs/AI providers — [User Data](https://support.google.com/googleplay/android-developer/answer/10144311)
- Play account deletion: in-app path **and** web link, data deleted too, retention disclosed — [Account deletion](https://support.google.com/googleplay/android-developer/answer/13327111)
- Android 14+: `microphone` foreground service type and `FOREGROUND_SERVICE_MICROPHONE` + `RECORD_AUDIO`; generally cannot be started while the app is in the background — [FGS types](https://developer.android.com/develop/background-work/services/fgs/service-types); types must be declared in Play Console — [same](https://developer.android.com/develop/background-work/services/fgs/service-types)

### Inferences
- UI: consent gate before first recording, "tell everyone present" confirmation per session, persistent recording indicator and notification, stored consent record, no covert or call recording.
- Meeting transcripts will often contain sensitive data, so assume Art. 12 applies.
- Sending audio/text to a foreign transcription/LLM/hosting/tunnel provider, or a user connecting Claude/ChatGPT to the MCP server, is likely a cross-border transfer and third-party AI sharing: disclose it at connector-consent time.

### Gaps (needs a lawyer)
- Whether the app operator (vs. the recording user) is controller/processor; which licences/permits and fees apply; whether enforcement has started in practice; effect of household/personal-use exemptions.
- Consent rule for recording under Art. 309 bis (all-party vs. meeting presumption), and laws of other countries where users record.
- The Arabic official texts of the law, regulations and Penal Code were not read.

## 10. Top risks and biggest uncertainties (summary for the writer)

### Takeaway
Risks: (1) cross-user leak via owner/service role, pooled session state, unfiltered search index or ids; (2) token theft/shared keys; (3) prompt injection from transcripts into the user's other tools; (4) audio or transcripts surviving in temp files, backups, logs; (5) legal: PDPL licences, cross-border, recording consent.

### Cited Findings
- See sections 5 ([RLS](https://www.postgresql.org/docs/current/ddl-rowsecurity.html)), 1 ([shared key](https://claude.com/docs/connectors/building/authentication)), 6 ([OWASP](https://cheatsheetseries.owasp.org/cheatsheets/LLM_Prompt_Injection_Prevention_Cheat_Sheet.html)), 9 ([CMS](https://cms.law/en/are/legal-updates/egypt-s-pdpl-executive-regulations-issued-one-year-compliance-countdown-begins)).

### Inferences
- Build order for "a few hours": schema + RLS + two-user test → four tools → PAT verifier + PAT screen → tunnel/Caddy → add in Claude and Claude Code → OAuth.

### Gaps
- Claude client behaviour for OAuth and headers has had recent bugs; only a live test settles it. Nothing here was executed.
- GitHub API rate limit blocked a systematic issue/release survey; FastMCP-specific Claude issues were not reviewed.
