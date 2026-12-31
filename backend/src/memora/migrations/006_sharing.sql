-- Runs as memora_owner. Teammates can join a Business workspace with a one-time invite code.
-- Membership changes go through these functions only, because nobody may read or write another
-- person's membership rows directly.
SET LOCAL search_path = app, public;

CREATE TABLE workspace_invites (
  code_hash bytea PRIMARY KEY,
  workspace_id uuid NOT NULL REFERENCES workspaces ON DELETE CASCADE,
  created_by uuid NOT NULL REFERENCES users ON DELETE CASCADE,
  expires_at timestamptz NOT NULL,
  used_at timestamptz);
ALTER TABLE workspace_invites ENABLE ROW LEVEL SECURITY;  -- no policy: only the functions reach it

CREATE FUNCTION invite_to_workspace(p_workspace uuid, p_hash bytea, p_hours int) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = app, pg_temp AS $$
BEGIN
  IF NOT EXISTS (SELECT FROM workspace_members WHERE workspace_id = p_workspace
                 AND user_id = me() AND role = 'owner' AND kind = 'business') THEN
    RAISE insufficient_privilege;
  END IF;
  INSERT INTO workspace_invites (code_hash, workspace_id, created_by, expires_at)
  VALUES (p_hash, p_workspace, me(), now() + make_interval(hours => p_hours));
END $$;

-- The workspace joined, or NULL if the code is wrong, used or expired.
CREATE FUNCTION join_workspace(p_hash bytea) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = app, pg_temp AS $$
DECLARE w uuid; BEGIN
  IF me() IS NULL THEN RAISE insufficient_privilege; END IF;
  UPDATE workspace_invites SET used_at = now()
  WHERE code_hash = p_hash AND used_at IS NULL AND expires_at > now()
  RETURNING workspace_id INTO w;
  IF w IS NULL THEN RETURN NULL; END IF;
  INSERT INTO workspace_members (workspace_id, kind, user_id, role)
  VALUES (w, 'business', me(), 'member') ON CONFLICT DO NOTHING;
  RETURN w;
END $$;

-- The signed-in person's workspaces, their own first, with who owns each and how many are in it.
CREATE FUNCTION my_workspaces()
RETURNS TABLE (id uuid, kind text, name text, role text, owner_email text, members int)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = app, pg_temp AS $$
  SELECT w.id, w.kind, w.name, m.role,
         (SELECT u.email FROM workspace_members o JOIN users u ON u.id = o.user_id
          WHERE o.workspace_id = w.id AND o.role = 'owner' LIMIT 1),
         (SELECT count(*)::int FROM workspace_members x WHERE x.workspace_id = w.id)
  FROM workspace_members m JOIN workspaces w ON w.id = m.workspace_id
  WHERE m.user_id = me()
  ORDER BY (m.role = 'owner') DESC, w.kind DESC, w.id $$;

CREATE FUNCTION workspace_people(p_workspace uuid)
RETURNS TABLE (user_id uuid, email text, role text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = app, pg_temp AS $$
  SELECT m.user_id, u.email, m.role
  FROM workspace_members m JOIN users u ON u.id = m.user_id
  WHERE m.workspace_id = p_workspace
    AND EXISTS (SELECT FROM workspace_members mine
                WHERE mine.workspace_id = p_workspace AND mine.user_id = me())
  ORDER BY (m.role = 'owner') DESC, u.email $$;

-- The owner can remove a member; a member can leave. The owner cannot be removed.
CREATE FUNCTION remove_member(p_workspace uuid, p_user uuid) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path = app, pg_temp AS $$
DECLARE mine text; n int; BEGIN
  SELECT role INTO mine FROM workspace_members WHERE workspace_id = p_workspace AND user_id = me();
  IF mine IS NULL OR NOT (mine = 'owner' OR p_user = me()) THEN RETURN false; END IF;
  DELETE FROM workspace_members
  WHERE workspace_id = p_workspace AND user_id = p_user AND role <> 'owner';
  GET DIAGNOSTICS n = ROW_COUNT;
  RETURN n > 0;
END $$;

REVOKE ALL ON FUNCTION invite_to_workspace, join_workspace, my_workspaces, workspace_people,
  remove_member FROM PUBLIC;
GRANT EXECUTE ON FUNCTION invite_to_workspace, join_workspace, my_workspaces, workspace_people,
  remove_member TO memora_app;
