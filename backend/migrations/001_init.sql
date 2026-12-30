create extension if not exists vector;
create extension if not exists pgcrypto;

create table users (
  id uuid primary key default gen_random_uuid(),
  email text not null unique check (email = lower(email)),
  password_hash text not null,
  name text not null,
  summary_language text not null default 'auto' check (summary_language in ('auto','ar','en')),
  created_at timestamptz not null default now()
);
create table login_tokens (
  token_hash bytea primary key,
  user_id uuid not null references users on delete cascade,
  expires_at timestamptz not null
);
create table workspaces (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null references users on delete cascade,
  name text not null,
  type text not null check (type in ('personal','business')),
  created_at timestamptz not null default now()
);
create table workspace_members (
  workspace_id uuid not null references workspaces on delete cascade,
  user_id uuid not null references users on delete cascade,
  role text not null default 'member' check (role in ('owner','member')),
  primary key (workspace_id, user_id)
);
create index on workspace_members (user_id);

-- One recorded or uploaded conversation. Consent is mandatory.
create table sessions (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references workspaces on delete cascade,
  created_by uuid not null references users on delete cascade,
  title text not null,
  source text not null check (source in ('recording','upload')),
  recorded_at timestamptz not null default now(),
  duration_s real,
  language text,
  summary text,
  status text not null default 'queued' check (status in ('queued','processing','ready','failed')),
  stage text not null default 'transcribe' check (stage in ('transcribe','extract','embed','done')),
  attempts int not null default 0,
  locked_at timestamptz,
  error text,
  consent_at timestamptz not null,
  consent_version text not null,
  audio_path text,
  keep_audio boolean not null default false,
  audio_deleted_at timestamptz,
  created_at timestamptz not null default now(),
  unique (id, workspace_id)
);
create index on sessions (workspace_id, recorded_at desc);
create index on sessions (status, created_at) where status in ('queued','processing');

-- The composite keys stop a row pointing at a session in another workspace.
create table segments (
  session_id uuid not null,
  workspace_id uuid not null,
  idx int not null,
  start_s real not null,
  end_s real not null,
  text text not null,
  embedding vector(768),
  tsv tsvector generated always as (to_tsvector('simple', text)) stored,
  primary key (session_id, idx),
  foreign key (session_id, workspace_id) references sessions (id, workspace_id) on delete cascade
);
create index on segments using gin (tsv);
create index on segments (workspace_id);

create table decisions (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null,
  workspace_id uuid not null,
  text text not null,
  segment_idx int not null,
  foreign key (session_id, workspace_id) references sessions (id, workspace_id) on delete cascade,
  foreign key (session_id, segment_idx) references segments (session_id, idx) on delete cascade
);
create table tasks (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null,
  workspace_id uuid not null,
  text text not null,
  assignee text,
  due_text text,
  status text not null default 'open' check (status in ('open','done')),
  segment_idx int not null,
  created_at timestamptz not null default now(),
  foreign key (session_id, workspace_id) references sessions (id, workspace_id) on delete cascade,
  foreign key (session_id, segment_idx) references segments (session_id, idx) on delete cascade
);
create index on decisions (workspace_id);
create index on tasks (workspace_id, status);

-- Row-level security: every query runs as app.user_id, set per transaction.
create function app_user() returns uuid language sql stable
  as $$ select nullif(current_setting('app.user_id', true), '')::uuid $$;
create function is_member(ws uuid) returns boolean language sql stable security definer set search_path = public
  as $$ select exists (select 1 from workspace_members where workspace_id = ws and user_id = app_user()) $$;
create function is_owner(ws uuid) returns boolean language sql stable security definer set search_path = public
  as $$ select exists (select 1 from workspaces where id = ws and owner_id = app_user()) $$;

alter table workspaces enable row level security;
alter table workspace_members enable row level security;
alter table sessions enable row level security;
alter table segments enable row level security;
alter table decisions enable row level security;
alter table tasks enable row level security;

create policy ws_read on workspaces for select using (owner_id = app_user() or is_member(id));
create policy ws_insert on workspaces for insert with check (owner_id = app_user());
create policy ws_update on workspaces for update using (owner_id = app_user());
create policy ws_delete on workspaces for delete using (owner_id = app_user());
create policy wm_read on workspace_members for select using (is_member(workspace_id));
create policy wm_insert on workspace_members for insert with check (is_owner(workspace_id));
create policy wm_delete on workspace_members for delete using (is_owner(workspace_id));
create policy s_read on sessions for select using (is_member(workspace_id));
create policy s_insert on sessions for insert with check (is_member(workspace_id) and created_by = app_user());
create policy s_update on sessions for update using (is_member(workspace_id));
create policy s_delete on sessions for delete using (created_by = app_user() or is_owner(workspace_id));
create policy seg_read on segments for select using (is_member(workspace_id));
create policy dec_read on decisions for select using (is_member(workspace_id));
create policy task_read on tasks for select using (is_member(workspace_id));
create policy task_update on tasks for update using (is_member(workspace_id));

grant usage on schema public to memora_app, memora_worker;
grant select, insert, update, delete on all tables in schema public to memora_app;
revoke insert, update, delete on segments, decisions from memora_app;
revoke insert, delete on tasks from memora_app;
grant select, insert, update, delete on sessions, segments, decisions, tasks to memora_worker;
grant select on users, workspaces, workspace_members to memora_worker;
