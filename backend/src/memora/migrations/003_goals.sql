-- Runs as memora_owner. A goal is what the conversation is trying to reach; it is kept beside the
-- decisions because both are a line of text with the place it was said.
SET LOCAL search_path = app, public;
ALTER TABLE decisions ADD COLUMN kind text NOT NULL DEFAULT 'decision'
  CHECK (kind IN ('decision', 'goal'));
