#!/usr/bin/env bash
set -euo pipefail

command -v npx >/dev/null || { echo "Node.js/npm is required."; exit 1; }
read -rp "Supabase project ref: " PROJECT_REF
read -rp "Exact deployed app origin (e.g. https://your-app.bolt.host): " APP_ORIGIN
read -rsp "One-time bootstrap secret (32+ random characters): " BOOTSTRAP_ADMIN_SECRET
echo

[ -n "$PROJECT_REF" ] && [ -n "$APP_ORIGIN" ] && [ "${#BOOTSTRAP_ADMIN_SECRET}" -ge 24 ] || { echo "Project ref, app origin and a 24+ character bootstrap secret are required."; exit 1; }

npx supabase login
npx supabase link --project-ref "$PROJECT_REF"
npx supabase db push --remote
npx supabase functions deploy bootstrap-global-admin
npx supabase functions deploy invite-user
npx supabase secrets set APP_ORIGIN="$APP_ORIGIN" BOOTSTRAP_ADMIN_SECRET="$BOOTSTRAP_ADMIN_SECRET"

echo "Database migrations and Edge Functions deployed. Bootstrap the first administrator, verify it, then run: npx supabase secrets unset BOOTSTRAP_ADMIN_SECRET"
