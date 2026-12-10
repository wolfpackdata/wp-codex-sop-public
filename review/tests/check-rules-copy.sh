#!/usr/bin/env bash
# check-rules-copy.sh: this repo's AGENTS.md carries a copy of the Code Review Rules block as its
# last section. The copy must match review/code-review-rules.md (line endings aside).
#
# Exit 0 when it matches, 1 otherwise.
set -uf

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
AGENTS="$HERE/../AGENTS.md"
if cmp -s <(sed -n '/^## Code Review Rules$/,$p' "$AGENTS" | tr -d '\r') \
          <(tr -d '\r' < "$HERE/code-review-rules.md"); then
  echo "PASS agents-copy: AGENTS.md section matches review/code-review-rules.md"
else
  echo "FAIL agents-copy: AGENTS.md '## Code Review Rules' differs from review/code-review-rules.md"
  exit 1
fi
