#!/usr/bin/env bash
# Creates .env with random local secrets. Never overwrites an existing one.
set -euo pipefail
cd "$(dirname "$0")/.."
[ -e .env ] && { echo ".env already exists"; exit 0; }
r() { openssl rand -hex 24; }
umask 077
O=$(r); A=$(r); W=$(r)
cat > .env <<ENV
DB_OWNER_PASSWORD=$O
DB_APP_PASSWORD=$A
DB_WORKER_PASSWORD=$W
DATABASE_OWNER_URL=postgres://memora_owner:$O@127.0.0.1:5433/memora
DATABASE_APP_URL=postgres://memora_app:$A@127.0.0.1:5433/memora
DATABASE_WORKER_URL=postgres://memora_worker:$W@127.0.0.1:5433/memora
ENV
echo "created .env"
