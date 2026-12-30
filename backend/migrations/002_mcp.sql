-- OAuth 2.1 sign-in for AI assistants. Only hashes of codes and tokens are stored.
create table oauth_clients (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  redirect_uris text[] not null,
  created_at timestamptz not null default now()
);
create table oauth_codes (
  code_hash bytea primary key,
  client_id uuid not null references oauth_clients on delete cascade,
  user_id uuid not null references users on delete cascade,
  redirect_uri text not null,
  challenge text not null,
  expires_at timestamptz not null
);
create table mcp_connections (
  id uuid primary key default gen_random_uuid(),
  client_id uuid not null references oauth_clients on delete cascade,
  user_id uuid not null references users on delete cascade,
  access_hash bytea not null unique,
  refresh_hash bytea not null unique,
  access_expires_at timestamptz not null,
  refresh_expires_at timestamptz not null,
  created_at timestamptz not null default now()
);
create index on mcp_connections (user_id);
grant select, insert, update, delete on oauth_clients, oauth_codes, mcp_connections to memora_app;
