SET search_path = app, public;
SET ROLE memora_app;
SELECT register_user('g|a','a@x') AS a \gset
SELECT register_user('g|b','b@x') AS b \gset
BEGIN; SELECT set_config('app.user_id', :'a', true) \g /dev/null
INSERT INTO sessions(id,workspace_id,created_by,started_at,consent_confirmed_at,title) SELECT '00000000-0000-0000-0000-00000000000a', id, :'a', now(), now(),'A mtg' FROM workspaces WHERE kind='business';
INSERT INTO chunks(session_id,workspace_id,body) SELECT s.id,s.workspace_id,b FROM sessions s, (VALUES ('بص يا باشا، we need to finish the dashboard قبل يوم الخميس، and send the report للعميل'),('راجعنا الميزانية مع مستشفى السلام والـdeadline اتغير')) v(b);
INSERT INTO api_tokens(user_id,token_hash,expires_at) VALUES (:'a', '\x01', now()+interval '1 day'), (:'a','\x02', now()-interval '1 day');
COMMIT;
\echo '1 no identity, app rows (want 0):'
SELECT count(*) FROM sessions;
BEGIN; SELECT set_config('app.user_id', :'b', true) \g /dev/null
\echo '2 user B sees A rows: sessions, chunks, workspaces (want 0 0 2):'
SELECT (SELECT count(*) FROM sessions),(SELECT count(*) FROM chunks),(SELECT count(*) FROM workspaces);
\echo '3 B deletes A session (want DELETE 0):'
WITH d AS (DELETE FROM sessions WHERE id='00000000-0000-0000-0000-00000000000a' RETURNING 1) SELECT count(*) FROM d;
COMMIT;
\echo '4 B writes into A workspace (want RLS error):'
RESET ROLE; SELECT workspace_id AS aw FROM sessions LIMIT 1 \gset
SELECT workspace_id AS ap FROM workspace_members WHERE user_id=:'a' AND kind='personal' \gset
SET ROLE memora_app; BEGIN; SELECT set_config('app.user_id', :'b', true) \g /dev/null
INSERT INTO sessions(workspace_id,started_at,consent_confirmed_at) VALUES (:'aw',now(),now()); ROLLBACK;
\echo '5 second member in Personal (want unique error):'
RESET ROLE; INSERT INTO workspace_members VALUES (:'ap','personal',:'b','member');
SET ROLE memora_mcp;
\echo '6 token valid / expired / unknown (want id, null, null):'
SELECT user_for_token('\x01') = :'a' ok, user_for_token('\x02') expired, user_for_token('\x03') unknown;
BEGIN; SELECT set_config('app.user_id', :'a', true) \g /dev/null
\echo '7 mcp reads A chunks (want 2):'
SELECT count(*) FROM chunks;
\echo '8 search hits:'
SELECT q, (SELECT count(*) FROM chunks WHERE tsv @@ (websearch_to_tsquery('english',ar_norm(q)) || websearch_to_tsquery('simple',ar_norm(q)) || websearch_to_tsquery('arabic',ar_norm(q)))) hits
FROM (VALUES ('dashboard'),('reports'),('الميزانيه'),('ميزانية'),('مستشفي'),('deadline'),('عميل'),('unicorn')) v(q);
COMMIT;
\echo '9 mcp write (want permission denied):'
BEGIN; SELECT set_config('app.user_id', :'a', true) \g /dev/null
UPDATE sessions SET title='x'; ROLLBACK;
\echo '10 mcp after transaction, identity gone (want 0):'
SELECT count(*) FROM sessions;
\echo '11 owner without identity on forced table (want 0):'
RESET ROLE; SET ROLE memora_owner; SELECT count(*) FROM sessions;
RESET ROLE; SET ROLE memora_app; BEGIN; SELECT set_config('app.user_id', :'a', true) \g /dev/null
DELETE FROM sessions; SELECT count(*) AS chunks_after_delete FROM chunks; COMMIT;
