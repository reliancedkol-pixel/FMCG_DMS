#!/usr/bin/env bash
set -euo pipefail

OWNER="${GITHUB_OWNER:-pronab20}"
REPO="${GITHUB_REPO:-fmcg-distribution-dms}"
FULL="$OWNER/$REPO"

command -v gh >/dev/null || { echo "GitHub CLI (gh) is required: https://cli.github.com/"; exit 1; }
gh auth status >/dev/null 2>&1 || { echo "Run: gh auth login"; exit 1; }

if ! gh repo view "$FULL" >/dev/null 2>&1; then
  gh repo create "$FULL" --private --source=. --remote=origin --push
else
  if [ ! -d .git ]; then git init -b main; fi
  if ! git remote get-url origin >/dev/null 2>&1; then git remote add origin "https://github.com/$FULL.git"; fi
  git add .
  if ! git diff --cached --quiet; then git commit -m "Build Bolt-ready FMCG Distribution Management System"; fi
  git branch -M main
  git push -u origin main
fi

echo "Private repository: https://github.com/$FULL"
