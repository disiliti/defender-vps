#!/usr/bin/env bash
# stamp_repo.sh — ganti placeholder <owner>/<repo> pada README agar URL raw GitHub valid.
set -euo pipefail
OWNER="${1:-}"
REPO="${2:-}"
[ -z "$OWNER" ] && { echo "Usage: scripts/stamp_repo.sh <owner> <repo>"; exit 1; }
[ -z "$REPO" ] && { echo "Usage: scripts/stamp_repo.sh <owner> <repo>"; exit 1; }

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

# target files yang perlu di-stamp
FILES=(
  "$ROOT/README.md"
  "$ROOT/ddos-guardian/README.md"
)

for f in "${FILES[@]}"; do
  [ -f "$f" ] || continue
  sed -i "s#https://raw.githubusercontent.com/<your-username>/<your-repo>/main/#https://raw.githubusercontent.com/${OWNER}/${REPO}/main/#g" "$f" || true
  sed -i "s#https://raw.githubusercontent.com/<owner>/<repo>/main/#https://raw.githubusercontent.com/${OWNER}/${REPO}/main/#g" "$f" || true
done

echo "Stamped placeholders with ${OWNER}/${REPO}"
