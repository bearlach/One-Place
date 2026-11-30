#!/usr/bin/env bash
# Pengecekan READ-ONLY ke Supabase memakai service role key dari .env lokal.
# Service role melewati RLS — jangan jalankan di mesin/publik bersama.
#
# Pakai:
#   bash scripts/supabase_env_check.sh            # lihat 10 room terakhir
#   bash scripts/supabase_env_check.sh <uuid>     # filter room milik user itu

set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_FILE="$ROOT/.env"

if [[ ! -f "$ENV_FILE" ]]; then
  echo "ERROR: .env belum ada. Jalankan: cp .env.example .env" >&2
  exit 1
fi

if ! command -v curl >/dev/null 2>&1; then
  echo "ERROR: curl tidak ditemukan." >&2
  exit 1
fi

# shellcheck disable=SC1090
set -a && source "$ENV_FILE" && set +a

: "${SUPABASE_URL:?SUPABASE_URL kosong di .env}"
: "${SUPABASE_SERVICE_ROLE_KEY:?SUPABASE_SERVICE_ROLE_KEY kosong di .env}"

if [[ "$SUPABASE_SERVICE_ROLE_KEY" == replace_with_service_role_key* \
   || "$SUPABASE_SERVICE_ROLE_KEY" == YOUR_* \
   || "$SUPABASE_SERVICE_ROLE_KEY" == "<"* ]]; then
  echo "ERROR: SUPABASE_SERVICE_ROLE_KEY masih placeholder. Isi dulu di .env." >&2
  exit 1
fi

USER_ID="${1:-}"
ARGS=(-G --data-urlencode "select=id_room,nama_room,kode,id_admin" --data-urlencode "limit=10")
if [[ -n "$USER_ID" ]]; then
  ARGS+=(--data-urlencode "id_admin=eq.$USER_ID")
fi

HEADERS=(
  -H "apikey: $SUPABASE_SERVICE_ROLE_KEY"
  -H "Authorization: Bearer $SUPABASE_SERVICE_ROLE_KEY"
  -H "Accept: application/json"
)

echo "Mengecek family_room${USER_ID:+ untuk id_admin=$USER_ID} ..."
curl -fsS "${HEADERS[@]}" "${ARGS[@]}" "$SUPABASE_URL/rest/v1/family_room"
echo

if [[ -n "$USER_ID" ]]; then
  echo "Mengecek parents ..."
  curl -fsS "${HEADERS[@]}" -G \
    --data-urlencode "select=id_user,nama,id_room" \
    --data-urlencode "id_user=eq.$USER_ID" \
    "$SUPABASE_URL/rest/v1/parents"
  echo

  echo "Mengecek child ..."
  curl -fsS "${HEADERS[@]}" -G \
    --data-urlencode "select=id_user,nama,id_room" \
    --data-urlencode "id_user=eq.$USER_ID" \
    "$SUPABASE_URL/rest/v1/child"
  echo
fi

echo "Selesai. Key tidak pernah ditampilkan."
