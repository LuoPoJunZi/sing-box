# Contributing

Thanks for helping improve this sing-box management script.

## Development Principles

- Keep CLI behavior stable by default.
- Prefer small, isolated changes.
- Avoid mixing refactor and feature changes in one PR.
- Never remove user-facing commands without migration notes.

## Script Style

- Target shell: `bash`.
- Every `.sh` file must declare its Bash shebang, including sourced modules.
- Prefer quoted variables (`"$var"`) unless intentional word splitting is required.
- Forward arguments with `"$@"` or `"${@:N}"`, and iterate arrays with `"${array[@]}"`.
- Prefer `command -v` for executable checks and `printf` for formatted output.
- Use function-local variables for temporary state; shared runtime globals should be explicit.
- Prefer explicit function boundaries and single responsibility per file/module.
- Keep destructive operations (`rm -rf`, service stop/disable) guarded by clear conditions.

## Core Module Layout

- `src/core.sh`: module loading order and compatibility wrappers.
- `src/core/admin/`: menu rendering, menu action mapping, CLI dispatch, update, uninstall.
- `src/core/domain/`: Reality domain pool storage, health checks, weighted pick logic, and CLI commands.
- `src/core/env/`: shared protocol lists, change-action lists, defaults, and built-in Reality domains.
- `src/core/node/`: create/add/change/delete write flows and protocol parameter preparation.
- `src/core/query/`: config parsing, info display, URL/QR rendering, and all-node output.
- `src/core/runtime/`: service control, cron, doctor diagnostics, snapshots, and rollback.
- `src/core/sub/`: subscription generation.
- `src/core/ui/`: output helpers and interactive prompt helpers.
- `src/core/validate/`: input, domain, port, UUID, and path validation.
- `src/core/utils/`: runtime utility helpers for download, BBR, logs, and DNS.
- `src/lib/`: shared helpers used by both install-time and runtime flows.

Admin layering rule:

- `menu.sh` renders the menu and reads the user choice.
- `menu_actions.sh` maps menu choices to command arguments.
- `dispatch.sh` is the unified execution path for CLI and menu commands.

## Quality Checks

Use ShellCheck **0.12.0** and shfmt **3.15.0** locally. `scripts/tool-versions.sh`
is the shared tool-version baseline; `scripts/check-shell.sh` and
`scripts/check-shfmt.sh` refuse other versions before scanning files. CI downloads the exact official Linux archive
and verifies its SHA-256 instead of using the runner's distribution package.
Install the matching binary from the [official ShellCheck release](https://github.com/koalaman/shellcheck/releases/tag/v0.12.0)
and put it on `PATH`; no global ShellCheck rules are disabled to work around version drift.

Start with `bash scripts/lint.sh` for all offline checks. `bash scripts/test.sh` runs only offline tests.
The real-core test and VPS tests are explicit opt-in commands; ordinary lint never installs services or accesses GitHub.
New tests should go into `tests/unit/` or `tests/integration/`, with reusable input in `tests/fixtures/`.
See [Architecture](docs/ARCHITECTURE.md) for module boundaries and a reproducible diagnostic benchmark.

CI now runs:

- `scripts/check-shell.sh` (warning-level ShellCheck; sourced modules only exclude cross-file global/source analysis rules)
- `scripts/check-shfmt.sh` (pinned shfmt formatting check)
- `tests/integration/test-install-cli.sh`
- `tests/unit/test-dispatch.sh`
- `tests/integration/test-runtime-safety.sh`
- `tests/unit/test-download-security.sh`
- `tests/unit/test-dns-migration.sh`
- `tests/integration/test-update-transaction.sh`
- `tests/unit/test-upstream-compat.sh`
- `tests/unit/test-build-security.sh` (Go/x/net boundaries, missing metadata, replacements and read-only probes)
- `tests/integration/test-sing-box-release.sh` (downloads the verified recommended sing-box release and validates all 23 production configurations)
- `tests/integration/test-upstream-runtime.sh` (opt-in verified upstream binaries; loopback-only long-connection tests and an explicit known-failure Reality reproduction)
- `shfmt -d -i 4 -ci -sr`
- `scripts/check-structure.sh`
- `scripts/check-share-links.sh`
- `tests/integration/test-share-output.sh`
- `scripts/check-release.sh`

Please run equivalent checks locally before opening a PR.

Run `bash tests/integration/test-upstream-runtime.sh` explicitly for the network-backed
runtime suite. It requires Node 18+, jq, curl and tar; all listeners use `127.0.0.1`,
all files are temporary, and it never uses systemd, firewall rules or a public tunnel.
It checks cloudflared version/protocol CLI only, not Cloudflare edge connectivity.
On Windows/Git Bash, supply already verified `CADDY_BIN`, `SING_BOX_CORE_BIN` and
`CLOUDFLARED_BIN`; Linux downloads the recommended binaries with GitHub SHA-256 checks.
The two Reality probes must first receive data and EOF from their direct control
target. A fallback that forwards the data but does not propagate EOF in 3 seconds
is reported as `XFAIL ... NOT FIXED`, not a passing security fix. Set
`UPSTREAM_REALITY_REQUIRE_FIXED=1` to make it block strict fix acceptance. No field
change, timeout tweak or passing Caddy test should be presented as a Reality fix.
The normal offline suite skips both network-backed integration entry points.

The stable compatibility baseline is sing-box 1.14.11; it is not a security claim.
`sb doctor` reads Caddy `build-info` and core `version`. It never invokes Go:
even `go version -m` may initialize telemetry/cache state. Complete missing
metadata manually with a binary copy on an isolated development machine;
Go is never installed by doctor and unverified metadata must remain a warning.
GO-2026-6603/GO-2026-6617 need Go 1.26.9 (or 1.27.2+) and x/net 0.60.0+;
eMudhra needs Go 1.26.10 (or 1.27.3+); GO-2026-6859 needs Go 1.26.11 (or 1.27.4+).
Missing metadata and unreviewed replacements/toolchains must warn, never pass.
Check effective module replacements, not just the requested version. A current
official binary can still have old build dependencies. Do not present this
limited metadata check as a full vulnerability scan or a public exploit test.
Reality versions outside the explicit reviewed list must remain unreviewed until
the dependency/code and isolated EOF behavior have been checked; never infer a
fix from a newer version number. Do not silently patch or replace upstream cores.

When preparing a public release, run `RELEASE_CHECK_STRICT_TAG=1 bash scripts/check-release.sh` if you want the check to fail when the tag already exists locally.

## Repository Hygiene

- Keep local memory, environment-specific reports, credentials, certificates, caches, logs, and generated archives out of Git.
- `AGENTS.md`, `LOCAL_WORK_MEMORY.md`, `LOCAL_SING_BOX_BLOG.md`, `docs/TEST_REPORT_*.md`, and `tests/e2e/loopback-proxy.py` are local-only.
- Run `bash scripts/check-repo-hygiene.sh` before committing; the same check runs in CI.
- Release archives are generated from tracked files in the target commit, so ignored and untracked workspace files are never packaged.

Local helper:

- `bash scripts/check-shell.sh`
- `bash scripts/check-shfmt.sh`
- `bash scripts/lint.sh`
- `bash tests/e2e/smoke.sh`

## Commit/PR Guidance

- Use clear commit messages with scope (example: `refactor(core): split query module`).
- Include test notes in PR description (what commands were verified).
- For behavior changes, include before/after examples from CLI output.
- For releases, update `src/init.sh` and add the matching `### 主要变化` section in `RELEASE_NOTES.md`.
