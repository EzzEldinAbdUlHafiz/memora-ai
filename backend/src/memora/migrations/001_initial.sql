-- Runs as memora_owner. Every table that holds memories forces row-level security,
-- so even the owner sees nothing unless app.user_id names a member of the workspace.
CREATE SCHEMA app;
SET LOCAL search_path = app, public;

CREATE FUNCTION me() RETURNS uuid LANGUAGE sql STABLE AS
$$ SELECT nullif(current_setting('app.user_id', true), '')::uuid $$;

-- Arabic spelling variants, digits and Arabic prefixes glued to English words.
CREATE FUNCTION ar_norm(t text) RETURNS text LANGUAGE sql IMMUTABLE PARALLEL SAFE AS $$
  SELECT translate(regexp_replace(regexp_replace(regexp_replace(
    lower(normalize(t, NFKC)), '[ً-ٰٟ]', '', 'g'),
    '([ء-ي])ـ*([a-z0-9])', '\1 \2', 'g'), 'ـ', '', 'g'),
    'أإآٱىةؤئ٠١٢٣٤٥٦٧٨٩', 'اااايهوي0123456789') $$;
CREATE FUNCTION mix_tsv(t text) RETURNS tsvector LANGUAGE sql IMMUTABLE PARALLEL SAFE AS $$
  SELECT to_tsvector('english'::regconfig, app.ar_norm(t))
      || to_tsvector('simple'::regconfig,  app.ar_norm(t))
      || to_tsvector('arabic'::regconfig,  app.ar_norm(t)) $$;
CREATE FUNCTION mix_query(q text) RETURNS tsquery LANGUAGE sql IMMUTABLE PARALLEL SAFE AS $$
  SELECT websearch_to_tsquery('english'::regconfig, app.ar_norm(q))
      || websearch_to_tsquery('simple'::regconfig,  app.ar_norm(q))
      || websearch_to_tsquery('arabic'::regconfig,  app.ar_norm(q)) $$;

-- identity
CREATE TABLE users (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  provider_sub text UNIQUE NOT NULL,          -- "google|<sub>", never the email
  email text,
  created_at timestamptz NOT NULL DEFAULT now());
CREATE TABLE workspaces (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  kind text NOT NULL CHECK (kind IN ('personal','business')),
  name text NOT NULL,
  UNIQUE (id, kind));
CREATE TABLE workspace_members (
  workspace_id uuid NOT NULL,
  kind text NOT NULL,
  user_id uuid NOT NULL REFERENCES users ON DELETE CASCADE,
  role text NOT NULL DEFAULT 'member',
  PRIMARY KEY (workspace_id, user_id),
  FOREIGN KEY (workspace_id, kind) REFERENCES workspaces (id, kind) ON DELETE CASCADE);
CREATE UNIQUE INDEX personal_has_one_member ON workspace_members (workspace_id) WHERE kind = 'personal';
CREATE INDEX ON workspace_members (user_id);
CREATE TABLE api_tokens (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL REFERENCES users ON DELETE CASCADE,
  kind text NOT NULL CHECK (kind IN ('app','mcp')),
  token_hash bytea UNIQUE NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  expires_at timestamptz NOT NULL,
  revoked_at timestamptz);

-- memories
CREATE TABLE sessions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL REFERENCES workspaces ON DELETE CASCADE,
  created_by uuid REFERENCES users ON DELETE SET NULL,
  title text,
  started_at timestamptz NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  consent_confirmed_at timestamptz NOT NULL,
  status text NOT NULL DEFAULT 'uploading'
    CHECK (status IN ('uploading','queued','transcribing','ready','failed')),
  error text,
  duration_ms int,
  transcribed_ms int NOT NULL DEFAULT 0,
  audio_deleted_at timestamptz,
  UNIQUE (id, workspace_id));
CREATE INDEX ON sessions (workspace_id, started_at DESC, id);
CREATE TABLE segments (
  session_id uuid NOT NULL,
  workspace_id uuid NOT NULL,
  start_ms int NOT NULL,
  end_ms int NOT NULL,
  speaker text,
  body text NOT NULL,
  PRIMARY KEY (session_id, start_ms),
  FOREIGN KEY (session_id, workspace_id) REFERENCES sessions (id, workspace_id) ON DELETE CASCADE);
-- Search passages: neighbouring segments joined together.
CREATE TABLE chunks (
  session_id uuid NOT NULL,
  workspace_id uuid NOT NULL,
  start_ms int NOT NULL,
  end_ms int NOT NULL,
  body text NOT NULL,
  tsv tsvector GENERATED ALWAYS AS (mix_tsv(body)) STORED,
  PRIMARY KEY (session_id, start_ms),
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
CREATE POLICY own ON workspaces FOR SELECT USING (id IN (
  SELECT workspace_id FROM workspace_members WHERE user_id = me()));
CREATE POLICY own ON api_tokens USING (user_id = me());
DO $$ DECLARE t text; BEGIN
  FOREACH t IN ARRAY ARRAY['sessions','segments','chunks'] LOOP
    EXECUTE format('ALTER TABLE app.%I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('ALTER TABLE app.%I FORCE ROW LEVEL SECURITY', t);
    EXECUTE format('CREATE POLICY member ON app.%I USING (workspace_id IN (
      SELECT workspace_id FROM app.workspace_members WHERE user_id = app.me()))', t);
  END LOOP; END $$;

-- The only operations that must act before, or outside, a signed-in user's own rows.
CREATE FUNCTION register_user(p_sub text, p_email text) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = app, pg_temp AS $$
DECLARE u uuid; w uuid; k text; BEGIN
  INSERT INTO users (provider_sub, email) VALUES (p_sub, p_email)
    ON CONFLICT (provider_sub) DO NOTHING RETURNING id INTO u;
  IF u IS NULL THEN
    SELECT id INTO u FROM users WHERE provider_sub = p_sub;
    RETURN u;
  END IF;
  FOREACH k IN ARRAY ARRAY['personal','business'] LOOP
    INSERT INTO workspaces (kind, name) VALUES (k, initcap(k)) RETURNING id INTO w;
    INSERT INTO workspace_members (workspace_id, kind, user_id, role) VALUES (w, k, u, 'owner');
  END LOOP;
  RETURN u;
END $$;
CREATE FUNCTION user_for_token(p_hash bytea, p_kind text) RETURNS uuid
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = app, pg_temp AS $$
  SELECT user_id FROM api_tokens
  WHERE token_hash = p_hash AND kind = p_kind AND revoked_at IS NULL AND expires_at > now() $$;
-- Deletes the signed-in user and every workspace nobody else belongs to.
CREATE FUNCTION delete_my_account() RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = app, pg_temp AS $$
BEGIN
  DELETE FROM workspaces w
  WHERE EXISTS (SELECT FROM workspace_members m WHERE m.workspace_id = w.id AND m.user_id = me())
    AND NOT EXISTS (SELECT FROM workspace_members m WHERE m.workspace_id = w.id AND m.user_id <> me());
  DELETE FROM users WHERE id = me();
END $$;

REVOKE ALL ON ALL FUNCTIONS IN SCHEMA app FROM PUBLIC;
GRANT USAGE ON SCHEMA app TO memora_app, memora_mcp;
GRANT EXECUTE ON FUNCTION me, ar_norm, mix_tsv, mix_query, user_for_token TO memora_app, memora_mcp;
GRANT EXECUTE ON FUNCTION register_user, delete_my_account TO memora_app;
GRANT SELECT, INSERT, UPDATE, DELETE ON sessions, segments, chunks TO memora_app;
GRANT SELECT, INSERT, UPDATE ON api_tokens TO memora_app;
GRANT SELECT ON users, workspaces, workspace_members TO memora_app;
GRANT SELECT ON sessions, segments, chunks, workspaces, workspace_members TO memora_mcp;
