#!/bin/bash
# File every issue draft in this folder on GitHub (needs: gh auth login).
# Usage: docs/issues/file-all.sh
set -euo pipefail
cd "$(dirname "$0")"
for f in [0-9]*.md; do
  title=$(sed -n 's/^title: "\(.*\)"$/\1/p' "$f")
  labels=$(sed -n 's/^labels: //p' "$f")
  body=$(awk 'n>=2{print} /^---$/{n++}' "$f")
  for l in ${labels//,/ }; do gh label create "$l" -R NeuralIO444/Starmax 2>/dev/null || true; done
  gh issue create -R NeuralIO444/Starmax --title "$title" --label "$labels" --body "$body"
done
