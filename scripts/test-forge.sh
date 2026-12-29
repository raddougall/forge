#!/usr/bin/env bash
# Offline launcher regression suite. Only the temporary project is modified.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
project="$tmp/example project"
mkdir -p "$project/scripts/jarvis" "$tmp/home/CodeDev" "$tmp/bin"
ln -s "$root" "$tmp/home/CodeDev/Jarvis"
cd "$project"
git init -q
printf 'JARVIS_BRANCH_POLICY=current\nJARVIS_AGENT=amp\n' > scripts/jarvis/.env.jarvis.local
cp scripts/jarvis/.env.jarvis.local "$tmp/original"
"$root/scripts/install-project-launcher.sh" . >/dev/null
"$root/scripts/install-project-launcher.sh" . >/dev/null
cmp "$tmp/original" scripts/jarvis/.env.jarvis.local
test ! -e scripts/forge/.env.forge.local
git check-ignore -q scripts/forge/.env.forge.local
git check-ignore -q scripts/jarvis/.env.jarvis.local
run() {
  env -i HOME="$tmp/home" PATH="$tmp/bin:$PATH" "$@"
}
for cmd in scripts/forge/forge.sh scripts/jarvis/jarvis.sh scripts/ralph/ralph.sh "$root/jarvis.sh" "$root/ralph.sh"; do
  run "$cmd" 0 | grep -q 'Forge received'
done
run JARVIS_HOME="$root" scripts/jarvis/sync-with-master.sh >/dev/null
run FORGE_HOME="$root" JARVIS_HOME=/missing scripts/forge/forge.sh 0 >/dev/null
mkdir -p .jarvis
echo 'fixture prompt' > .jarvis/prompt.md
cat > "$tmp/bin/amp" <<'AMP'
#!/bin/bash
cat > received
echo '<promise>COMPLETE</promise>'
AMP
chmod +x "$tmp/bin/amp"
echo '{"branchName":"test","userStories":[]}' > prd.json
run FORGE_COMMIT_MODE=agent FORGE_NETWORK_PREFLIGHT=0 FORGE_CLICKUP_SYNC_ON_START=0 FORGE_ERROR_FEEDBACK_ENABLED=0 scripts/forge/forge.sh 1 > "$tmp/result"
grep -q 'fixture prompt' received
grep -q 'Branch policy for this run: current' "$tmp/result"
test -f forge.log
echo 'FORGE_PROMPT_FILE=/missing' > scripts/forge/.env.forge.local
if run scripts/jarvis/jarvis.sh 0 2>/dev/null; then exit 1; fi
run FORGE_PROMPT_FILE="$root/prompt.md" JARVIS_PROMPT_FILE=/missing "$root/forge.sh" 0 >/dev/null
echo 'Forge launcher tests passed'
