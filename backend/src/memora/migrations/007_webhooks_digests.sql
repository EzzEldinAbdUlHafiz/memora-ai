-- Runs as memora_owner.
SET LOCAL search_path = app, public;

-- One address per workspace that is told when a transcript or an analysis is ready.
CREATE TABLE webhooks (
  workspace_id uuid PRIMARY KEY REFERENCES workspaces ON DELETE CASCADE,
  url text NOT NULL,
  secret text NOT NULL,          -- signs each delivery, so the receiver can check it is ours
  last_status text,
  last_at timestamptz);

-- A digest is text the user's assistant wrote about a span of days.
CREATE TABLE digests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL REFERENCES workspaces ON DELETE CASCADE,
  period_start date NOT NULL,
  period_end date NOT NULL,
  body text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (workspace_id, period_start, period_end));

DO $$ DECLARE t text; BEGIN
  FOREACH t IN ARRAY ARRAY['webhooks','digests'] LOOP
    EXECUTE format('ALTER TABLE app.%I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('ALTER TABLE app.%I FORCE ROW LEVEL SECURITY', t);
    EXECUTE format('CREATE POLICY member ON app.%I USING (workspace_id IN (
      SELECT workspace_id FROM app.workspace_members WHERE user_id = app.me()))', t);
  END LOOP; END $$;
GRANT SELECT, INSERT, UPDATE, DELETE ON webhooks, digests TO memora_app;
GRANT SELECT ON digests TO memora_mcp;
