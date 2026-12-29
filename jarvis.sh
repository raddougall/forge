#!/bin/bash
# Compatibility entry point for installations predating Forge.
# Usage: ./jarvis.sh [max_iterations]

set -e

MAX_ITERATIONS=${1:-10}
if [ "$#" -gt 0 ]; then shift; fi
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec "$SCRIPT_DIR/forge.sh" "$MAX_ITERATIONS" "$@"
