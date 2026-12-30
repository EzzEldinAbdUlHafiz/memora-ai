-- Things a conversation left undecided. Shown as suggestions, always with their source line.
create table open_questions (
  id uuid primary key default gen_random_uuid(),
  session_id uuid not null,
  workspace_id uuid not null,
  text text not null,
  segment_idx int not null,
  dismissed_at timestamptz,
  foreign key (session_id, workspace_id) references sessions (id, workspace_id) on delete cascade,
  foreign key (session_id, segment_idx) references segments (session_id, idx) on delete cascade
);
create index on open_questions (workspace_id) where dismissed_at is null;
alter table open_questions enable row level security;
create policy oq_read on open_questions for select using (is_member(workspace_id));
create policy oq_update on open_questions for update using (is_member(workspace_id));
grant select, update on open_questions to memora_app;
grant select, insert, update, delete on open_questions to memora_worker;
alter table tasks add column snoozed_until timestamptz;
