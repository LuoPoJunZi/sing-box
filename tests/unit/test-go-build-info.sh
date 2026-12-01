#!/usr/bin/env bash
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"
command -v node > /dev/null || {
    echo '[go-build-info] Node >= 18 is required for development tests' >&2
    exit 1
}
node --test tests/unit/test-go-build-info.mjs
