#!/usr/bin/env bash
# Creates the environment on first run, then starts the transcriber.
set -euo pipefail
cd "$(dirname "$0")"
[ -d .venv ] || { uv venv --python 3.12 .venv; VIRTUAL_ENV="$PWD/.venv" uv pip install -r requirements.txt; }
export LD_LIBRARY_PATH="$(.venv/bin/python -c 'import nvidia.cublas.lib as a, nvidia.cudnn.lib as b; print(list(a.__path__)[0] + ":" + list(b.__path__)[0])' 2>/dev/null):${LD_LIBRARY_PATH:-}"
exec .venv/bin/python server.py
