#!/bin/bash
set -euo pipefail
root="$(cd "$(dirname "$0")" && pwd)"
fixture=$(mktemp -d)
trap 'rm -rf "$fixture"' EXIT
cd "$fixture"
git init -q -b dev/check-CU-1247bx0nx37
echo /prd.json > .gitignore
printf 'export function offset(page, size) {\n  return page * size;\n}\n' > page.js
git add page.js .gitignore
git -c user.name=Fixture -c user.email=fixture@example.invalid commit -qm 'Fixture CU-1247bx0nx37'
echo '{"branchName":"dev/check-CU-1247bx0nx37","userStories":[{"id":"CU-1247bx0nx37-1","description":"Fix offset. Page numbers start at 1. Change only the return statement to subtract one from page before multiplying by size.","acceptanceCriteria":["offset(1,20) equals 0","offset(3,10) equals 20"],"passes":false}]}' > prd.json
patch=$("$root/jarvis.sh" local --file page.js)
printf '%s\n' "$patch" | git apply -
printf 'export function offset(page, size) {\n  return (page - 1) * size;\n}\n' | diff - page.js
echo "Verified exact offline pagination fix"
