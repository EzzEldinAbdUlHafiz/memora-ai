-- Runs as memora_owner. A folder groups recordings inside one workspace, for example one company.
SET LOCAL search_path = app, public;

CREATE TABLE folders (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  workspace_id uuid NOT NULL REFERENCES workspaces ON DELETE CASCADE,
  name text NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (id, workspace_id));
CREATE UNIQUE INDEX folder_names ON folders (workspace_id, lower(name));
-- A recording can only sit in a folder of its own workspace. Deleting a folder keeps its recordings.
ALTER TABLE sessions ADD COLUMN folder_id uuid,
  ADD FOREIGN KEY (folder_id, workspace_id) REFERENCES folders (id, workspace_id)
    ON DELETE SET NULL (folder_id);
CREATE INDEX ON sessions (folder_id);

ALTER TABLE folders ENABLE ROW LEVEL SECURITY;
ALTER TABLE folders FORCE ROW LEVEL SECURITY;
CREATE POLICY member ON folders USING (workspace_id IN (
  SELECT workspace_id FROM app.workspace_members WHERE user_id = app.me()));
GRANT SELECT, INSERT, UPDATE, DELETE ON folders TO memora_app;
GRANT SELECT ON folders TO memora_mcp;
