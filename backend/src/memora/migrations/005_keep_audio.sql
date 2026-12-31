-- Runs as memora_owner. The person recording can choose to keep the audio after transcription.
SET LOCAL search_path = app, public;
ALTER TABLE sessions ADD COLUMN keep_audio boolean NOT NULL DEFAULT false;
