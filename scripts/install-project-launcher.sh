#!/usr/bin/env bash
set -euo pipefail

TARGET_DIR="${1:-$(pwd)}"
TARGET_DIR="$(cd "$TARGET_DIR" && pwd)"
TARGET_FORGE_DIR="$TARGET_DIR/scripts/forge"
TARGET_RALPH_DIR="$TARGET_DIR/scripts/ralph"
TARGET_CLICKUP_DIR="$TARGET_DIR/scripts/clickup"

mkdir -p "$TARGET_FORGE_DIR" "$TARGET_RALPH_DIR" "$TARGET_CLICKUP_DIR"

ensure_env_var() {
  local file="$1"
  local key="$2"
  local default_value="${3:-}"
  if [ ! -f "$file" ]; then
    touch "$file"
  fi
  if ! grep -Eq "^${key}=" "$file"; then
    printf '%s=%s\n' "$key" "$default_value" >> "$file"
  fi
}

write_blank_clickup_env_file() {
  local file="$1"
  cat > "$file" <<'CLICKUP_ENV'
CLICKUP_CLIENT_ID=
CLICKUP_CLIENT_SECRET=
CLICKUP_REDIRECT_URI=http://localhost:3333/clickup/callback
CLICKUP_AUTH_CODE=
CLICKUP_API_BASE=https://api.clickup.com/api/v2
CLICKUP_TOKEN=
CLICKUP_LIST_ID=
CLICKUP_LIST_URL=
CLICKUP_STATUS_TODO="to do"
FORGE_STORY_ORDER_MODE="priority"
CLICKUP_STATUS_IN_PROGRESS="in progress"
CLICKUP_STATUS_TESTING=testing
CLICKUP_COMMENT_AUTHOR_LABEL=Forge/Codex
CLICKUP_PRUNE_MISSING=0
CLICKUP_SYNC_APPEND_PROGRESS=1
CLICKUP_GITHUB_REPO_URL=
CLICKUP_ATTACH_COMMIT_LINKS=1
CLICKUP_POST_TESTING_COMMENT=1
CLICKUP_MOVE_TO_TESTING=1
CLICKUP_MOVE_TO_IN_PROGRESS=1
CLICKUP_DRY_RUN=0
CLICKUP_WORKSPACE_ID=
CLICKUP_DIRECTIVES_DOC_URL=
CLICKUP_DIRECTIVES_DOC_ID=
CLICKUP_DIRECTIVES_PAGE_ID=
CLICKUP_DIRECTIVES_SOURCE_FILE=
CLICKUP_ENV
}

cat > "$TARGET_FORGE_DIR/forge.sh" <<'LAUNCHER'
#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
LOCAL_ENV_FILE="$PROJECT_ROOT/scripts/forge/.env.forge.local"
if [ ! -f "$LOCAL_ENV_FILE" ]; then
  LOCAL_ENV_FILE="$PROJECT_ROOT/scripts/jarvis/.env.jarvis.local"
fi
if [ -f "$LOCAL_ENV_FILE" ]; then
  set -a
  # shellcheck disable=SC1090
  source "$LOCAL_ENV_FILE"
  set +a
fi

FORGE_HOME="${FORGE_HOME:-${JARVIS_HOME:-${RALPH_HOME:-}}}"
if [ -z "$FORGE_HOME" ]; then
  for candidate in "$HOME/CodeDev/Forge" "$HOME/CodeDev/Jarvis" "$HOME/CodeDev/Ralph"; do
    if [ -x "$candidate/forge.sh" ] || [ -x "$candidate/jarvis.sh" ]; then
      FORGE_HOME="$candidate"
      break
    fi
  done
fi
: "${FORGE_HOME:?Set FORGE_HOME to the shared Forge checkout}"
MASTER_FORGE="$FORGE_HOME/forge.sh"
if [ ! -x "$MASTER_FORGE" ]; then
  MASTER_FORGE="$FORGE_HOME/jarvis.sh"
  # Bridge new settings for installations still using the previous runtime.
  for key in "${!FORGE_@}"; do
    export "JARVIS_${key#FORGE_}=${!key}"
  done
fi

if [ ! -x "$MASTER_FORGE" ]; then
  echo "Master Forge launcher not found or not executable: $MASTER_FORGE" >&2
  echo "Set FORGE_HOME (or legacy RALPH_HOME) to your Forge repo path." >&2
  exit 1
fi

export FORGE_PROJECT_DIR="$PROJECT_ROOT"
export JARVIS_PROJECT_DIR="$PROJECT_ROOT"
# Backward-compat for scripts that still read RALPH_PROJECT_DIR.
export RALPH_PROJECT_DIR="${RALPH_PROJECT_DIR:-$FORGE_PROJECT_DIR}"
exec "$MASTER_FORGE" "$@"
LAUNCHER
chmod +x "$TARGET_FORGE_DIR/forge.sh"

cat > "$TARGET_FORGE_DIR/sync-with-master.sh" <<'SYNC_WITH_MASTER'
#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FORGE_HOME="${FORGE_HOME:-${JARVIS_HOME:-${RALPH_HOME:-}}}"
if [ -z "$FORGE_HOME" ]; then
  for candidate in "$HOME/CodeDev/Forge" "$HOME/CodeDev/Jarvis" "$HOME/CodeDev/Ralph"; do
    if [ -x "$candidate/forge.sh" ] || [ -x "$candidate/jarvis.sh" ]; then
      FORGE_HOME="$candidate"
      break
    fi
  done
fi
: "${FORGE_HOME:?Set FORGE_HOME to the shared Forge checkout}"

MASTER_INSTALLER="$FORGE_HOME/scripts/install-project-launcher.sh"
if [ ! -x "$MASTER_INSTALLER" ]; then
  echo "Master Forge installer not found or not executable: $MASTER_INSTALLER" >&2
  echo "Set FORGE_HOME (or legacy RALPH_HOME) to your Forge repo path." >&2
  exit 1
fi

exec "$MASTER_INSTALLER" "$PROJECT_ROOT"
SYNC_WITH_MASTER
chmod +x "$TARGET_FORGE_DIR/sync-with-master.sh"

cat > "$TARGET_FORGE_DIR/house-party-protocol.sh" <<'HOUSE_PARTY'
#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# Marvel-inspired "full access" preset for unattended Codex runs.
export FORGE_AGENT=codex
export RALPH_AGENT=codex
export FORGE_CODEX_ENABLE_NETWORK=1
export RALPH_CODEX_ENABLE_NETWORK=1
export FORGE_CODEX_GLOBAL_FLAGS="--sandbox danger-full-access -a never"
export RALPH_CODEX_GLOBAL_FLAGS="$FORGE_CODEX_GLOBAL_FLAGS"
export FORGE_CODEX_SANDBOX_EXPECTED="danger-full-access"
export RALPH_CODEX_SANDBOX_EXPECTED="$FORGE_CODEX_SANDBOX_EXPECTED"

if [[ -z "${FORGE_CODEX_FLAGS:-${JARVIS_CODEX_FLAGS:-${RALPH_CODEX_FLAGS:-}}}" ]]; then
  export FORGE_CODEX_FLAGS="--color never"
  export RALPH_CODEX_FLAGS="$FORGE_CODEX_FLAGS"
fi

exec "$SCRIPT_DIR/forge.sh" "$@"
HOUSE_PARTY
chmod +x "$TARGET_FORGE_DIR/house-party-protocol.sh"

cat > "$TARGET_RALPH_DIR/ralph.sh" <<'RALPH_SHIM'
#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "$SCRIPT_DIR/../forge/forge.sh" "$@"
RALPH_SHIM
chmod +x "$TARGET_RALPH_DIR/ralph.sh"

cat > "$TARGET_FORGE_DIR/README.md" <<'DOC'
# Forge Launcher (Project-Local)

This project uses the shared master Forge runtime.

- Primary launcher: `scripts/forge/forge.sh`
- Full-access launcher: `scripts/forge/house-party-protocol.sh`
- Legacy compatibility launcher: `scripts/ralph/ralph.sh`
- Manual sync helper: `scripts/forge/sync-with-master.sh`
- Default shared runtime path: `$HOME/CodeDev/Forge` (fallback `$HOME/CodeDev/Ralph`)
- Override path with: `FORGE_HOME=/path/to/Forge` (legacy `RALPH_HOME` still supported)

The launcher pins execution to this repo by exporting:

- `FORGE_PROJECT_DIR=<this repo root>`

That means all working files (`prd.json`, `progress.txt`, `archive/`, logs, branch tracking) stay inside this project directory.
Story iterations are expected to write inside this project root (code changes, tests, commits, ClickUp state updates).
Read-only restrictions apply to paths outside this project root.

Before each run, master Forge auto-syncs project-local wrappers/docs/templates from Forge defaults.
This sync is additive and does not overwrite existing secret values in local env files.

## Local secrets (recommended)

Existing `scripts/jarvis/.env.jarvis.local` is used until you create the Forge file. Move all settings together.

Create `scripts/forge/.env.forge.local` for local-only secrets and runtime flags (for example `OPENAI_API_KEY`).
The launcher auto-loads this file before running Forge.

Example:

```bash
cp scripts/forge/.env.forge.example scripts/forge/.env.forge.local
```

## Usage

```bash
FORGE_AGENT=codex ./scripts/forge/forge.sh
```

```bash
./scripts/forge/house-party-protocol.sh [max_iterations]
```

Legacy equivalent (still works):

```bash
RALPH_AGENT=codex ./scripts/ralph/ralph.sh
```

## Optional per-project prompt override

If you need project-specific prompt customization without forking the full runtime,
create `.forge/prompt.md` in this project (legacy `.ralph/prompt.md` also supported).
DOC

if [ ! -f "$TARGET_FORGE_DIR/.env.forge.example" ]; then
  cat > "$TARGET_FORGE_DIR/.env.forge.example" <<'FORGE_ENV'
# Local-only Forge/Codex secrets (do not commit actual values)
OPENAI_API_KEY=

# Optional runtime defaults
# FORGE_AGENT=codex
# FORGE_CODEX_GLOBAL_FLAGS="--sandbox workspace-write -a never"
# FORGE_CODEX_FLAGS="--color never"
# FORGE_CODEX_ENABLE_NETWORK=1
# FORGE_CODEX_CAPABILITY_PREFLIGHT=1
# FORGE_CODEX_CAPABILITY_PREFLIGHT_STRICT=0
# FORGE_CODEX_ITERATION_TIMEOUT_SECONDS=1800
# FORGE_COMMIT_MODE=runner
# FORGE_RUNNER_COMMIT_REQUIRE_CLEAN_START=1
# FORGE_CLICKUP_SYNC_ON_START=1
# FORGE_CLICKUP_SYNC_STRICT=0
# FORGE_CLICKUP_AUTO_DEPLOY_ON_MAIN=0
# FORGE_CLICKUP_MAIN_COMPLETION_STATUS=testing
# FORGE_CLICKUP_DIRECTIVES_SYNC_ON_START=0
# FORGE_CLICKUP_DIRECTIVES_SYNC_STRICT=0
# FORGE_CLICKUP_DIRECTIVES_SYNC_BRANCH_POLICY=main_only
# FORGE_PINNED_SCOPE_MUTATION_POLICY=rollback
# FORGE_PROJECT_SYNC_ON_START=1
# FORGE_PROJECT_SYNC_STRICT=0
FORGE_ENV
fi

if [ ! -f "$TARGET_FORGE_DIR/.env.forge.local" ] && [ ! -f "$TARGET_DIR/scripts/jarvis/.env.jarvis.local" ]; then
  cp "$TARGET_FORGE_DIR/.env.forge.example" "$TARGET_FORGE_DIR/.env.forge.local"
fi


cat > "$TARGET_CLICKUP_DIR/get_oauth_token.sh" <<'CLICKUP_OAUTH'
#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FORGE_HOME="${FORGE_HOME:-${JARVIS_HOME:-${RALPH_HOME:-}}}"
if [ -z "$FORGE_HOME" ]; then
  for candidate in "$HOME/CodeDev/Forge" "$HOME/CodeDev/Jarvis" "$HOME/CodeDev/Ralph"; do
    if [ -x "$candidate/forge.sh" ] || [ -x "$candidate/jarvis.sh" ]; then
      FORGE_HOME="$candidate"
      break
    fi
  done
fi
: "${FORGE_HOME:?Set FORGE_HOME to the shared Forge checkout}"
MASTER_SCRIPT="$FORGE_HOME/scripts/clickup/get_oauth_token.sh"

if [ ! -x "$MASTER_SCRIPT" ]; then
  echo "Master ClickUp script not found or not executable: $MASTER_SCRIPT" >&2
  echo "Set FORGE_HOME (or legacy RALPH_HOME) to your Forge repo path." >&2
  exit 1
fi

cd "$PROJECT_ROOT"
exec "$MASTER_SCRIPT" "$@"
CLICKUP_OAUTH
chmod +x "$TARGET_CLICKUP_DIR/get_oauth_token.sh"

cat > "$TARGET_CLICKUP_DIR/sync_prd_to_clickup.sh" <<'CLICKUP_SYNC'
#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FORGE_HOME="${FORGE_HOME:-${JARVIS_HOME:-${RALPH_HOME:-}}}"
if [ -z "$FORGE_HOME" ]; then
  for candidate in "$HOME/CodeDev/Forge" "$HOME/CodeDev/Jarvis" "$HOME/CodeDev/Ralph"; do
    if [ -x "$candidate/forge.sh" ] || [ -x "$candidate/jarvis.sh" ]; then
      FORGE_HOME="$candidate"
      break
    fi
  done
fi
: "${FORGE_HOME:?Set FORGE_HOME to the shared Forge checkout}"
MASTER_SCRIPT="$FORGE_HOME/scripts/clickup/sync_prd_to_clickup.sh"

if [ ! -x "$MASTER_SCRIPT" ]; then
  echo "Master ClickUp script not found or not executable: $MASTER_SCRIPT" >&2
  echo "Set FORGE_HOME (or legacy RALPH_HOME) to your Forge repo path." >&2
  exit 1
fi

cd "$PROJECT_ROOT"
exec "$MASTER_SCRIPT" "$@"
CLICKUP_SYNC
chmod +x "$TARGET_CLICKUP_DIR/sync_prd_to_clickup.sh"

cat > "$TARGET_CLICKUP_DIR/sync_clickup_to_prd.sh" <<'CLICKUP_PULL'
#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FORGE_HOME="${FORGE_HOME:-${JARVIS_HOME:-${RALPH_HOME:-}}}"
if [ -z "$FORGE_HOME" ]; then
  for candidate in "$HOME/CodeDev/Forge" "$HOME/CodeDev/Jarvis" "$HOME/CodeDev/Ralph"; do
    if [ -x "$candidate/forge.sh" ] || [ -x "$candidate/jarvis.sh" ]; then
      FORGE_HOME="$candidate"
      break
    fi
  done
fi
: "${FORGE_HOME:?Set FORGE_HOME to the shared Forge checkout}"
MASTER_SCRIPT="$FORGE_HOME/scripts/clickup/sync_clickup_to_prd.sh"

if [ ! -x "$MASTER_SCRIPT" ]; then
  echo "Master ClickUp script not found or not executable: $MASTER_SCRIPT" >&2
  echo "Set FORGE_HOME (or legacy RALPH_HOME) to your Forge repo path." >&2
  exit 1
fi

cd "$PROJECT_ROOT"
exec "$MASTER_SCRIPT" "$@"
CLICKUP_PULL
chmod +x "$TARGET_CLICKUP_DIR/sync_clickup_to_prd.sh"

cat > "$TARGET_CLICKUP_DIR/sync_forge_directives_to_clickup.sh" <<'CLICKUP_DIRECTIVES'
#!/usr/bin/env bash
set -euo pipefail

PROJECT_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FORGE_HOME="${FORGE_HOME:-${JARVIS_HOME:-${RALPH_HOME:-}}}"
if [ -z "$FORGE_HOME" ]; then
  for candidate in "$HOME/CodeDev/Forge" "$HOME/CodeDev/Jarvis" "$HOME/CodeDev/Ralph"; do
    if [ -x "$candidate/forge.sh" ] || [ -x "$candidate/jarvis.sh" ]; then
      FORGE_HOME="$candidate"
      break
    fi
  done
fi
: "${FORGE_HOME:?Set FORGE_HOME to the shared Forge checkout}"
MASTER_SCRIPT="$FORGE_HOME/scripts/clickup/sync_forge_directives_to_clickup.sh"
if [ ! -x "$MASTER_SCRIPT" ]; then
  MASTER_SCRIPT="$FORGE_HOME/scripts/clickup/sync_jarvis_directives_to_clickup.sh"
fi

if [ ! -x "$MASTER_SCRIPT" ]; then
  echo "Master ClickUp script not found or not executable: $MASTER_SCRIPT" >&2
  echo "Set FORGE_HOME (or legacy RALPH_HOME) to your Forge repo path." >&2
  exit 1
fi

cd "$PROJECT_ROOT"
exec "$MASTER_SCRIPT" "$@"
CLICKUP_DIRECTIVES
chmod +x "$TARGET_CLICKUP_DIR/sync_forge_directives_to_clickup.sh"

cat > "$TARGET_CLICKUP_DIR/README.md" <<'CLICKUP_DOC'
# ClickUp Scripts (Project-Local Wrappers)

This project uses shared ClickUp scripts from Forge.

- `scripts/clickup/get_oauth_token.sh`
- `scripts/clickup/sync_clickup_to_prd.sh`
- `scripts/clickup/sync_prd_to_clickup.sh`
- `scripts/clickup/sync_forge_directives_to_clickup.sh`

These local wrappers execute the master scripts while keeping defaults project-local
(for example `PRD_FILE=./prd.json`).

## Local env file

Use the project-local env file (auto-created by installer):

Then load it before running commands:

```bash
set -a
source scripts/clickup/.env.clickup
set +a
```

## Task Update Conventions (Forge Runs)

For each story, post task activity comments during execution (`start`, `progress`, `testing`), prefixed with a `Forge/Codex` label. Forge/Codex should post these directly (do not ask the user to copy/paste updates).

Completion comment must include:

- what changed
- test commands run and pass/fail outcomes
- repo-relative paths of automated test files added/updated
- manual smoke-test outcome (or explicitly `none`)
- final outcome / ready-for-testing note

For traceability:

- attach commit links to the story task
- link related tasks (for example bug task linked to originating story task)
- use ClickUp task type `bug` for bug reports/fixes, not generic story/task type
- keep final ClickUp completion note aligned with the same implementation/test summary shared in terminal output
CLICKUP_DOC

if [ ! -f "$TARGET_CLICKUP_DIR/.env.clickup.example" ]; then
  write_blank_clickup_env_file "$TARGET_CLICKUP_DIR/.env.clickup.example"
fi

if [ ! -f "$TARGET_CLICKUP_DIR/.env.clickup" ]; then
  write_blank_clickup_env_file "$TARGET_CLICKUP_DIR/.env.clickup"
fi

ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup.example" "CLICKUP_CLIENT_ID" ""
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup.example" "CLICKUP_CLIENT_SECRET" ""
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup.example" "CLICKUP_REDIRECT_URI" "http://localhost:3333/clickup/callback"
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup.example" "CLICKUP_AUTH_CODE" ""
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup.example" "CLICKUP_API_BASE" "https://api.clickup.com/api/v2"
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup.example" "CLICKUP_TOKEN" ""
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup.example" "CLICKUP_LIST_ID" ""
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup.example" "CLICKUP_LIST_URL" ""
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup.example" "CLICKUP_STATUS_TODO" "\"to do\""
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup.example" "CLICKUP_STATUS_IN_PROGRESS" "\"in progress\""
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup.example" "CLICKUP_STATUS_TESTING" "testing"
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup.example" "CLICKUP_COMMENT_AUTHOR_LABEL" "Forge/Codex"
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup.example" "CLICKUP_PRUNE_MISSING" "0"
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup.example" "CLICKUP_SYNC_APPEND_PROGRESS" "1"
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup.example" "CLICKUP_GITHUB_REPO_URL" ""
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup.example" "CLICKUP_ATTACH_COMMIT_LINKS" "1"
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup.example" "CLICKUP_POST_TESTING_COMMENT" "1"
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup.example" "CLICKUP_MOVE_TO_TESTING" "1"
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup.example" "CLICKUP_MOVE_TO_IN_PROGRESS" "1"
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup.example" "CLICKUP_DRY_RUN" "0"
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup.example" "CLICKUP_WORKSPACE_ID" ""
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup.example" "CLICKUP_DIRECTIVES_DOC_URL" ""
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup.example" "CLICKUP_DIRECTIVES_DOC_ID" ""
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup.example" "CLICKUP_DIRECTIVES_PAGE_ID" ""
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup.example" "CLICKUP_DIRECTIVES_SOURCE_FILE" ""

ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup" "CLICKUP_CLIENT_ID" ""
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup" "CLICKUP_CLIENT_SECRET" ""
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup" "CLICKUP_REDIRECT_URI" "http://localhost:3333/clickup/callback"
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup" "CLICKUP_AUTH_CODE" ""
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup" "CLICKUP_API_BASE" "https://api.clickup.com/api/v2"
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup" "CLICKUP_TOKEN" ""
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup" "CLICKUP_LIST_ID" ""
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup" "CLICKUP_LIST_URL" ""
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup" "CLICKUP_STATUS_TODO" "\"to do\""
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup" "CLICKUP_STATUS_IN_PROGRESS" "\"in progress\""
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup" "CLICKUP_STATUS_TESTING" "testing"
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup" "CLICKUP_COMMENT_AUTHOR_LABEL" "Forge/Codex"
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup" "CLICKUP_PRUNE_MISSING" "0"
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup" "CLICKUP_SYNC_APPEND_PROGRESS" "1"
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup" "CLICKUP_GITHUB_REPO_URL" ""
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup" "CLICKUP_ATTACH_COMMIT_LINKS" "1"
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup" "CLICKUP_POST_TESTING_COMMENT" "1"
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup" "CLICKUP_MOVE_TO_TESTING" "1"
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup" "CLICKUP_MOVE_TO_IN_PROGRESS" "1"
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup" "CLICKUP_DRY_RUN" "0"
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup" "CLICKUP_WORKSPACE_ID" ""
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup" "CLICKUP_DIRECTIVES_DOC_URL" ""
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup" "CLICKUP_DIRECTIVES_DOC_ID" ""
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup" "CLICKUP_DIRECTIVES_PAGE_ID" ""
ensure_env_var "$TARGET_CLICKUP_DIR/.env.clickup" "CLICKUP_DIRECTIVES_SOURCE_FILE" ""

ensure_gitignore_entry() {
  local entry="$1"
  local file="$TARGET_DIR/.gitignore"
  if [ ! -f "$file" ]; then
    touch "$file"
  fi
  if ! grep -Fxq "$entry" "$file"; then
    printf '\n%s\n' "$entry" >> "$file"
  fi
}

ensure_gitignore_entry "scripts/forge/.env.forge.local"
ensure_gitignore_entry "scripts/clickup/.env.clickup"
ensure_gitignore_entry ".forge-iteration-prompt.*"
ensure_gitignore_entry ".forge-capability-prompt.*"
ensure_gitignore_entry ".forge-capability-last.*"
ensure_gitignore_entry ".forge-capability-stream.*"

ensure_gitignore_entry "scripts/jarvis/.env.jarvis.local"
ensure_gitignore_entry ".forge/"
ensure_gitignore_entry ".jarvis/"
ensure_gitignore_entry "forge.log"
ensure_gitignore_entry "jarvis.log"
mkdir -p "$TARGET_DIR/scripts/jarvis"
cat > "$TARGET_DIR/scripts/jarvis/jarvis.sh" <<'COMPAT'
#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "$SCRIPT_DIR/../forge/forge.sh" "$@"
COMPAT
chmod +x "$TARGET_DIR/scripts/jarvis/jarvis.sh"
cat > "$TARGET_DIR/scripts/jarvis/sync-with-master.sh" <<'COMPAT'
#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "$SCRIPT_DIR/../forge/sync-with-master.sh" "$@"
COMPAT
chmod +x "$TARGET_DIR/scripts/jarvis/sync-with-master.sh"
cat > "$TARGET_DIR/scripts/jarvis/house-party-protocol.sh" <<'COMPAT'
#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "$SCRIPT_DIR/../forge/house-party-protocol.sh" "$@"
COMPAT
chmod +x "$TARGET_DIR/scripts/jarvis/house-party-protocol.sh"
cat > "$TARGET_DIR/scripts/clickup/sync_jarvis_directives_to_clickup.sh" <<'COMPAT'
#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "$SCRIPT_DIR/sync_forge_directives_to_clickup.sh" "$@"
COMPAT
chmod +x "$TARGET_DIR/scripts/clickup/sync_jarvis_directives_to_clickup.sh"

echo "Installed Forge launcher at: $TARGET_FORGE_DIR"
echo "Installed Forge sync helper at: $TARGET_FORGE_DIR/sync-with-master.sh"
echo "Installed Ralph compatibility launcher at: $TARGET_RALPH_DIR"
echo "Installed ClickUp wrappers at: $TARGET_CLICKUP_DIR"
