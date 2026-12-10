#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
sql_file=${1:-}
if [[ -z "$sql_file" || ! -f "$sql_file" ]]; then
 echo 'Uso: ./scripts/demo.sh /caminho/para/seed-aprovado.sql' >&2
 echo 'O schema e os dados de demonstração pertencem ao backend; nenhum seed é presumido.' >&2
 exit 2
fi
docker compose exec -T db psql -v ON_ERROR_STOP=1 -U smartway -d smartway < "$sql_file"
