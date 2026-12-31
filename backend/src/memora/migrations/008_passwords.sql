-- Runs as memora_owner. Sign-in with an email and a password.
-- The app role cannot read this table: it can only create an account, or fetch the one hash it is
-- about to check.
SET LOCAL search_path = app, public;

CREATE TABLE passwords (
  user_id uuid PRIMARY KEY REFERENCES users ON DELETE CASCADE,
  hash text NOT NULL);
ALTER TABLE passwords ENABLE ROW LEVEL SECURITY;  -- no policy: only the functions reach it

-- The new user, or NULL if the email already has an account.
CREATE FUNCTION register_with_password(p_email text, p_hash text) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = app, pg_temp AS $$
DECLARE u uuid; BEGIN
  IF EXISTS (SELECT FROM users WHERE provider_sub = 'password|' || p_email) THEN RETURN NULL; END IF;
  u := register_user('password|' || p_email, p_email);
  INSERT INTO passwords (user_id, hash) VALUES (u, p_hash) ON CONFLICT DO NOTHING;
  IF NOT FOUND THEN RETURN NULL; END IF;  -- two sign-ups at the same moment: the first one wins
  RETURN u;
END $$;

CREATE FUNCTION password_account(p_email text) RETURNS TABLE (id uuid, hash text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = app, pg_temp AS $$
  SELECT u.id, p.hash FROM users u JOIN passwords p ON p.user_id = u.id
  WHERE u.provider_sub = 'password|' || p_email $$;

REVOKE ALL ON FUNCTION register_with_password, password_account FROM PUBLIC;
GRANT EXECUTE ON FUNCTION register_with_password, password_account TO memora_app;
