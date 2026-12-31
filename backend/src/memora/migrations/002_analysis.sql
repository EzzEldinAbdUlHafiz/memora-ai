-- Runs as memora_owner. What an assistant worked out from a transcript: a summary, tasks, decisions.
SET LOCAL search_path = app, public;

ALTER TABLE sessions ADD COLUMN summary text, ADD COLUMN analysed_at timestamptz;

-- start_ms is the transcript line that proves the item, when the assistant named one.
CREATE TABLE tasks (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  session_id uuid NOT NULL,
  workspace_id uuid NOT NULL,
  body text NOT NULL,
  assignee text,
  due_text text,
  start_ms int,
  done boolean NOT NULL DEFAULT false,
  position int NOT NULL,
  FOREIGN KEY (session_id, workspace_id) REFERENCES sessions (id, workspace_id) ON DELETE CASCADE);
CREATE INDEX ON tasks (workspace_id, done);
CREATE INDEX ON tasks (session_id);
CREATE TABLE decisions (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  session_id uuid NOT NULL,
  workspace_id uuid NOT NULL,
  body text NOT NULL,
  start_ms int,
  position int NOT NULL,
  FOREIGN KEY (session_id, workspace_id) REFERENCES sessions (id, workspace_id) ON DELETE CASCADE);
CREATE INDEX ON decisions (session_id);

DO $$ DECLARE t text; BEGIN
  FOREACH t IN ARRAY ARRAY['tasks','decisions'] LOOP
    EXECUTE format('ALTER TABLE app.%I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('ALTER TABLE app.%I FORCE ROW LEVEL SECURITY', t);
    EXECUTE format('CREATE POLICY member ON app.%I USING (workspace_id IN (
      SELECT workspace_id FROM app.workspace_members WHERE user_id = app.me()))', t);
  END LOOP; END $$;
GRANT SELECT, INSERT, UPDATE, DELETE ON tasks, decisions TO memora_app;
GRANT SELECT ON tasks, decisions TO memora_mcp;
