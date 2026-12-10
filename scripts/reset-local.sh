#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
echo 'ATENÇÃO: este comando apaga permanentemente os volumes e todos os dados locais.'
if [[ "${1:-}" != "--delete-local-data" ]]; then
 echo 'Para confirmar: ./scripts/reset-local.sh --delete-local-data' >&2; exit 2
fi
docker compose down --volumes
docker compose up -d --wait db
# Reapply migrations and seed only when provided by the backend team.
