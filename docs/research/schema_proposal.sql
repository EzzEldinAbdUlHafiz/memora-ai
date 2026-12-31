CREATE EXTENSION IF NOT EXISTS pg_trgm;
CREATE ROLE memora_owner NOLOGIN;
CREATE ROLE memora_app LOGIN NOBYPASSRLS;
CREATE ROLE memora_mcp LOGIN NOBYPASSRLS;
GRANT CREATE ON DATABASE postgres TO memora_owner;
SET ROLE memora_owner;
CREATE SCHEMA app;
SET search_path = app, public;

CREATE FUNCTION me() RETURNS uuid LANGUAGE sql STABLE AS
$$ SELECT nullif(current_setting('app.user_id', true), '')::uuid $$;

CREATE FUNCTION ar_norm(t text) RETURNS text LANGUAGE sql IMMUTABLE PARALLEL SAFE AS $$
  SELECT translate(regexp_replace(regexp_replace(regexp_replace(
    lower(normalize(t, NFKC)), '[ً-ٰٟ]', '', 'g'),
    '([ء-ي])ـ*([a-z0-9])', '\1 \2', 'g'), 'ـ', '', 'g'),
    'أإآٱىةؤئ٠١٢٣٤٥٦٧٨٩', 'اااايهوي0123456789') $$;
CREATE FUNCTION mix_tsv(t text) RETURNS tsvector LANGUAGE sql IMMUTABLE PARALLEL SAFE AS $$
  SELECT to_tsvector('english'::regconfig, app.ar_norm(t))
      || to_tsvector('simple'::regconfig,  app.ar_norm(t))
      || to_tsvector('arabic'::regconfig,  app.ar_norm(t)) $$;

-- identity
CREATE TABLE users (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), provider_sub text UNIQUE NOT NULL,
  email text NOT NULL, created_at timestamptz NOT NULL DEFAULT now());
CREATE TABLE workspaces (id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  kind text NOT NULL CHECK (kind IN ('personal','business')), name text NOT NULL, UNIQUE (id, kind));
CREATE TABLE workspace_members (workspace_id uuid NOT NULL, kind text NOT NULL,
  user_id uuid NOT NULL REFERENCES users ON DELETE CASCADE, role text NOT NULL DEFAULT 'member',
  PRIMARY KEY (workspace_id, user_id),
  FOREIGN KEY (workspace_id, kind) REFERENCES workspaces (id, kind) ON DELETE CASCADE);
CREATE UNIQUE INDEX personal_has_one_member ON workspace_members (workspace_id) WHERE kind = 'personal';
CREATE TABLE api_tokens (id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES users ON DELETE CASCADE, token_hash bytea UNIQUE NOT NULL,
  expires_at timestamptz NOT NULL, revoked_at timestamptz);

-- memories
CREATE TABLE sessions (id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL REFERENCES workspaces ON DELETE CASCADE,
  created_by uuid REFERENCES users ON DELETE SET NULL, title text, started_at timestamptz NOT NULL,
  status text NOT NULL DEFAULT 'uploading', consent_confirmed_at timestamptz NOT NULL,
  summary text, notes text, UNIQUE (id, workspace_id));
CREATE TABLE audio_files (session_id uuid PRIMARY KEY, workspace_id uuid NOT NULL, storage_key text NOT NULL,
  keep_audio boolean NOT NULL DEFAULT false, delete_requested_at timestamptz, deleted_verified_at timestamptz,
  FOREIGN KEY (session_id, workspace_id) REFERENCES sessions (id, workspace_id) ON DELETE CASCADE);
CREATE TABLE segments (id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, session_id uuid NOT NULL,
  workspace_id uuid NOT NULL, speaker text, start_ms int NOT NULL, end_ms int NOT NULL, body text NOT NULL,
  FOREIGN KEY (session_id, workspace_id) REFERENCES sessions (id, workspace_id) ON DELETE CASCADE);
CREATE TABLE chunks (id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, session_id uuid NOT NULL,
  workspace_id uuid NOT NULL, start_ms int, end_ms int, body text NOT NULL,
  tsv tsvector GENERATED ALWAYS AS (mix_tsv(body)) STORED, embedding real[],  -- vector(1024) with pgvector
  FOREIGN KEY (session_id, workspace_id) REFERENCES sessions (id, workspace_id) ON DELETE CASCADE);
CREATE TABLE items (id uuid PRIMARY KEY DEFAULT gen_random_uuid(), session_id uuid NOT NULL,
  workspace_id uuid NOT NULL, kind text NOT NULL CHECK (kind IN ('task','decision','suggestion')),
  body text NOT NULL, owner text, due_on date, status text NOT NULL DEFAULT 'open', quote text, start_ms int,
  FOREIGN KEY (session_id, workspace_id) REFERENCES sessions (id, workspace_id) ON DELETE CASCADE);
CREATE INDEX ON chunks USING gin (tsv);
CREATE INDEX ON chunks USING gin (ar_norm(body) gin_trgm_ops);

-- isolation
ALTER TABLE users ENABLE ROW LEVEL SECURITY;
ALTER TABLE workspaces ENABLE ROW LEVEL SECURITY;
ALTER TABLE workspace_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE api_tokens ENABLE ROW LEVEL SECURITY;
CREATE POLICY own ON users USING (id = me());
CREATE POLICY own ON workspace_members FOR SELECT USING (user_id = me());
CREATE POLICY own ON workspaces FOR SELECT USING (id IN (SELECT workspace_id FROM workspace_members));
CREATE POLICY own ON api_tokens USING (user_id = me());
DO $$ DECLARE t text; BEGIN
  FOREACH t IN ARRAY ARRAY['sessions','audio_files','segments','chunks','items'] LOOP
    EXECUTE format('ALTER TABLE app.%I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('ALTER TABLE app.%I FORCE ROW LEVEL SECURITY', t);
    EXECUTE format('CREATE POLICY member ON app.%I USING (workspace_id IN (SELECT workspace_id FROM app.workspace_members WHERE user_id = app.me()))', t);
  END LOOP; END $$;

CREATE FUNCTION register_user(p_sub text, p_email text) RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER
SET search_path = app, pg_temp AS $$ DECLARE u uuid; w uuid; k text; BEGIN
  SELECT id INTO u FROM users WHERE provider_sub = p_sub; IF u IS NOT NULL THEN RETURN u; END IF;
  INSERT INTO users(provider_sub, email) VALUES (p_sub, p_email) RETURNING id INTO u;
  FOREACH k IN ARRAY ARRAY['personal','business'] LOOP
    INSERT INTO workspaces(kind, name) VALUES (k, initcap(k)) RETURNING id INTO w;
    INSERT INTO workspace_members VALUES (w, k, u, 'owner'); END LOOP;
  RETURN u; END $$;
CREATE FUNCTION user_for_token(p_hash bytea) RETURNS uuid LANGUAGE sql STABLE SECURITY DEFINER
SET search_path = app, pg_temp AS
$$ SELECT user_id FROM api_tokens WHERE token_hash = p_hash AND revoked_at IS NULL AND expires_at > now() $$;
REVOKE ALL ON FUNCTION register_user, user_for_token FROM PUBLIC;
GRANT USAGE ON SCHEMA app TO memora_app, memora_mcp;
GRANT EXECUTE ON FUNCTION register_user TO memora_app;
GRANT EXECUTE ON FUNCTION user_for_token TO memora_mcp;
GRANT SELECT, INSERT, UPDATE, DELETE ON sessions, audio_files, segments, chunks, items, api_tokens TO memora_app;
GRANT SELECT, DELETE ON users TO memora_app;
GRANT SELECT ON workspaces, workspace_members TO memora_app;
GRANT SELECT ON sessions, segments, chunks, items, workspace_members, workspaces TO memora_mcp;
RESET ROLE;
