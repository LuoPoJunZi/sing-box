<div align="center">
  <h1>sing-box</h1>
  <p>One-command installation and node management for Linux servers</p>
  <p><strong>Easy setup · Clear menus · Reliable updates · Safe rollback</strong></p>

  <p>
    <a href="https://www.gnu.org/software/bash/"><img alt="Language: Bash" src="https://img.shields.io/badge/Language-Bash-4EAA25?style=flat-square&amp;logo=gnubash&amp;logoColor=white"></a>
    <img alt="Platform: Linux" src="https://img.shields.io/badge/Platform-Linux-FCC624?style=flat-square&amp;logo=linux&amp;logoColor=black">
    <a href="https://github.com/LuoPoJunZi/sing-box/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/LuoPoJunZi/sing-box?style=flat-square&amp;label=Version&amp;color=0A7FBC"></a>
    <a href="./LICENSE"><img alt="License: GPL-3.0" src="https://img.shields.io/github/license/LuoPoJunZi/sing-box?style=flat-square&amp;label=License&amp;color=007EC6"></a>
  </p>

  <p>
    <a href="./README.md"><img alt="简体中文" src="https://img.shields.io/badge/-%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87-244B5A?style=for-the-badge"></a>
    <a href="./README.en.md"><img alt="English" src="https://img.shields.io/badge/-ENGLISH-244B5A?style=for-the-badge"></a>
  </p>
</div>

---

## 1. Feature Overview

- 20+ protocols and combinations
- Menu-driven and command-driven workflows
- Subscription export (Base64 / temporary web endpoint)
- Reality domain pool management (health checks, weight, region)
- Cloudflare Tunnel support for no-public-IP scenarios

---

## 2. Environment Requirements

### 2.1 Server Runtime

- Ubuntu 20.04+
- Debian 11+
- CentOS 7+
- Architecture: `x86_64` / `arm64`
- Root user required
- Typical dependencies: `wget` `curl` `tar` `jq` (installer will try to install)

### 2.2 Development Environment

- Any environment with `bash` (Linux/macOS/WSL recommended)
- Recommended tools:
  - `shellcheck`
  - `shfmt`
- Optional:
  - A test VPS for integration checks

---

## 3. Quick Install (User)

```bash
bash <(curl -s -L https://raw.githubusercontent.com/LuoPoJunZi/sing-box/main/install.sh)
```

Fallback:

```bash
bash <(curl -s -L https://github.com/LuoPoJunZi/sing-box/raw/main/install.sh)
```

Common startup commands:

```bash
sb
sb help
sb version
sb status
```

---

## 4. Common Commands (User)

| Command | Description |
| --- | --- |
| `sb a <protocol>` | Add a node, e.g. `sb a reality` |
| `sb i <name>` | Show node details |
| `sb c <name>` | Change node settings |
| `sb d <name>` | Delete node |
| `sb sub` | Generate subscription |
| `sb all` | Print all node URLs |
| `sb log` | Tail runtime logs |
| `sb update [core|sh|caddy|cloudflared] [ver]` | Safely update a component with automatic rollback |
| `sb doctor` | Run system diagnostics (environment/colors/dependencies/services/ports/config/network/client compatibility) |
| `sb dry-run <command> [args...]` | Preview command without applying writes/restarts |
| `sb dry-run uninstall` | Preview the complete uninstall scope without deleting anything |
| `sb manifest [summary|list|raw]` | Show install manifest summary, details, or raw records |
| `sb backup list` | List configuration snapshots |
| `sb backup create [reason]` | Create a snapshot manually |
| `sb rollback [snapshot_id]` | Roll back to a snapshot |
| `sb domain list` | List Reality domain pool |
| `sb domain add <domain> [weight] [region]` | Add a domain |
| `sb domain del <domain>` | Remove/disable a domain |
| `sb domain test [region] [domain]` | Run health checks |
| `sb domain pick [region]` | Preview selected domain |

### 4.1 Share-Link Compatibility

- VLESS/Reality, VMess, Trojan, Hysteria2, TUIC, Shadowsocks, and SOCKS exports consistently escape remarks, paths, and credentials.
- Reality links include `sni`, `pbk`, `sid`, and `fp`; domain TLS links include an explicit SNI.
- Trojan and VMess-QUIC use only `pcs` for certificate pinning and no longer export `insecure/allowInsecure`.
- Hysteria2 follows its official `insecure=1 + pinSHA256` format. The common TUIC link uses `insecure=1 + pcs`; neither is allowed without a certificate pin.
- v2rayN currently does not map URI `pcs` to the sing-box public-key pin, so `sb info <config>` continues to print a secure `certificate_public_key_sha256` client snippet.
- Clients should use at least v2rayN `7.24.9` and Xray-core [`26.10.21`](https://github.com/XTLS/Xray-core/releases/tag/v26.10.21), the emergency eMudhra certificate security update. Withdrawn `26.10.10` / `26.10.17` builds should not be used. The latest stable release is [`26.12.31`](https://github.com/XTLS/Xray-core/releases/tag/v26.12.31); check the actual client core, not just the GUI version. Reality links retain `fp=chrome`, allowing the client to select its fingerprint. Xray XDRIVE is outside this project's sing-box server features.
- As of 2026-12-31, v2rayN [`7.25.6`](https://github.com/2dust/v2rayN/releases/tag/7.25.6) remains the stable release supporting and capping sing-box configurations at 1.14; [`8.0.7`](https://github.com/2dust/v2rayN/releases/tag/8.0.7) is a pre-release, and its version number is not proof of verified URI certificate-pin mapping. Apply the manual pinning guidance above when switching cores, and ensure TLS `sni` retains the original hostname if client-side subscription DNS pre-resolution is enabled. Existing share-link fields are unchanged. The [Xray node check](https://github.com/2dust/v2rayN/commit/d683298155bd35651fcbaaff26da6598497bf1d3) filters public VLESS/Trojan profiles without transport protection or encryption. Tests verify `security=tls` or `security=reality` on exported links. Actual client import remains unverified.
- If the certificate fingerprint cannot be calculated, the script refuses to generate that node's URL, QR code, or subscription entry instead of falling back to unverified TLS.
- Previously imported client profiles are not updated automatically. Run `sb url <config>` again or regenerate the subscription and re-import it after upgrading the script.

The compatibility implementation follows the [v2rayN allowInsecure migration note](https://github.com/2dust/v2rayN/discussions/9460), [v2rayN 7.24.9](https://github.com/2dust/v2rayN/releases/tag/7.24.9), [v2rayN 7.25.6](https://github.com/2dust/v2rayN/releases/tag/7.25.6), the [Xray-core v26.10.21 security update](https://github.com/XTLS/Xray-core/releases/tag/v26.10.21), the [Xray certificate-pinning advisory](https://github.com/XTLS/Xray-core/security/advisories/GHSA-5wf9-h793-w73c), the [Xray share-link proposal](https://github.com/XTLS/Xray-core/discussions/716), the [Hysteria2 URI Scheme](https://v2.hysteria.network/docs/developers/URI-Scheme/), and [sing-box TLS](https://sing-box.sagernet.org/configuration/shared/tls/).

### 4.2 Secure Updates and sing-box 1.14 Stable Compatibility

- Official components are downloaded from GitHub Releases and checked against each asset's SHA-256 digest. Missing or mismatched digests prevent replacement.
- Core and Caddy candidates are validated against the current configuration before replacement, followed by a service health check and automatic rollback on failure.
- Script updates preserve the install manifest, configuration snapshots, and Reality domain-pool data. cloudflared updates also check existing tunnel services.
- The cloudflared security floor is `2026.10.4`, with [`2026.12.2`](https://github.com/cloudflare/cloudflared/releases/tag/2026.12.2) as the recommended test baseline: `10.2` fixes [eMudhra certificate trust](https://blog.cloudflare.com/emudhra-certificate-compromise/), `10.4` fixes [metrics debug disclosure of command-line credentials](https://github.com/cloudflare/cloudflared/commit/8cc81c7fcc), `10.7` fixes the [HTTP/2 concurrent-stream regression](https://github.com/cloudflare/cloudflared/commit/87dfe005f2), `11.0` through `11.2` add the [Access matrix-parameter bypass fix](https://github.com/cloudflare/cloudflared/commit/3106f94), [OpenTelemetry 1.47.0 memory-limit fix](https://github.com/cloudflare/cloudflared/commit/1d50650), and [full QUIC stream version read fix](https://github.com/cloudflare/cloudflared/commit/710d9f8), `12.0` adds `TUN-11063`/`TUN-11509` improvements, and `12.1` through `12.2` bump to Go `1.27.5` and `x/net v0.64.0`, enforce TLS 1.3 minimum for edge connections, drop the legacy draft curve, and add optional `--pq` post-quantum `ML-DSA-44` certificate authentication (beta). Installation/updates reject older, unknown/prerelease and `2026.8.0/2026.8.1` path-regression versions; existing supported binaries are not silently replaced.
- New CFtunnel units use `/etc/sing-box/cftunnel/<port>.token` (directory `0700`, file `0600`, root-owned) through the official `--token-file` flag, not a command-line token. Metrics explicitly bind to `127.0.0.1:0`; automatic updates remain disabled. Credentials are recorded for node deletion/uninstall; failed creation removes its new unit/credential. Existing units are not overwritten or migrated automatically. Doctor inspects legacy token usage, managed-file permissions and metrics configuration without printing credentials or querying debug endpoints. Review overrides and actual listeners during maintenance; static checks do not prove running processes were migrated.
- The [Docker bridge/QUIC crash (#1737)](https://github.com/cloudflare/cloudflared/issues/1737) was closed on 2026-12-23 after `2026.12.1+` replaced the QUIC library, but remains unconfirmed on the original setup so log diagnostics remain; [`auto` HTTP/2 fallback (#1736)](https://github.com/cloudflare/cloudflared/issues/1736) and [initial registration timeout exit (#1815)](https://github.com/cloudflare/cloudflared/issues/1815) remain open. Restart/log diagnostics remain; existing tunnels are not automatically downgraded, switched to another protocol or restarted.
- The Caddy stable baseline is [`2.11.9`](https://github.com/caddyserver/caddy/releases/tag/v2.11.9), including the [`2.11.8` Host/path and proxy-header security fixes](https://github.com/caddyserver/caddy/releases/tag/v2.11.8) and its PHP directory-index regression fix. Generated configs use reverse proxies, without PHP, file serving or mTLS. Revalidate custom paths, request-body limits and conflicting mTLS policies. Updates validate existing configs with the candidate binary before replacement and stop on failure; `2.11.6` remains blocked for its streaming regression. Validate in isolation before scheduling maintenance.
- When cloudflared logs `Incoming request ended abruptly: context canceled` or `Request failed`, doctor reports HTTP, WebSocket, POST and large-response integrity checks and links the upstream #1852/#1861 reports. The #1854 16 KiB displacement report cannot be excluded from logs alone. Compare `--protocol http2` during a maintenance window. Existing tunnels are not switched automatically.
- For the [Linux IPv4 TCP vulnerability CVE-2026-98432](https://ubuntu.com/security/CVE-2026-98432) and the [TCP bind-cache local port-hijacking flaw CVE-2026-143532](https://www.cve.org/CVERecord?id=CVE-2026-143532) (relevant to multi-user/shared-container hosts), `sb doctor` only reports the running kernel, its installed package and vendor guidance; patch status stays unverified. Check vendor backports, Livepatch and container host kernels separately. Neither `uname -r`, an installed newer kernel nor an absent reboot marker proves the running kernel is fixed. [Disabling MPTCP alone is insufficient](https://access.redhat.com/security/vulnerabilities/RHSB-2026-016). Diagnosis does not update/reboot kernels or change sysctl, firewall or services; remediation requires separately scheduled maintenance.
- `sb doctor` distinguishes the minimum compatible sing-box version (`1.13.19`) from the recommended stable version (`1.14.12`) and reports legacy DNS servers, FakeIP, DNS rules, cache fields, remote rule-set HTTP clients, inline ACME, Reality client-auth conflicts, removed `ccm`/`ocm` services, and other migration risks per file.
- Plain `dns.servers[].address` entries in the main config can still be migrated transactionally. Special DNS servers, legacy DNS entries in node files, and conflicting 1.14 DNS rules block the update until they are handled manually.
- The recommended [sing-box 1.14.12](https://github.com/SagerNet/sing-box/releases/tag/v1.14.12) covers `1.14.10`'s removal of deprecated `ccm`/`ocm` services (update preflight locates and blocks configs containing them without rewriting files) and `1.14.12` FakeIP, WebSocket Host-header fallback, Tailscale SSH and OpenConnect fixes; `1.15.0-beta.7` remains a pre-release and default updates follow stable releases. For custom Reality inbounds with TLS client authentication, run `sb doctor` to locate conflicting files; updates to `1.14.9` or later stop at preflight. Default generated nodes avoid both conflicts.
- [Upstream Reality report #4610](https://github.com/SagerNet/sing-box/issues/4610) still applies to the reviewed uTLS fallback in `1.14.2` through `1.14.4`, `1.14.6`, `1.14.7`, `1.14.9`, `1.14.12`, `1.15.0-alpha.10`, `alpha.12` and `alpha.13`. Official `1.14.12` still reports `XFAIL/NOT FIXED` in local plaintext/wrong-SNI loopback probes. Client handshake compatibility changes do not establish a server EOF fix. Other versions remain explicitly unreviewed. Changing SNI/Short ID or reducing handshake timeouts is not a proven cure. Doctor does not probe public endpoints or modify nodes.
- `sb doctor` separately reads local Go/x/net build metadata for [GO-2026-6603](https://pkg.go.dev/vuln/GO-2026-6603) and [GO-2026-6617](https://pkg.go.dev/vuln/GO-2026-6617) (Go `1.26.9`/`1.27.2+` and `x/net v0.60.0`), while independently reporting the [GO-2026-6859 / CVE-2026-97054](https://pkg.go.dev/vuln/GO-2026-6859) HTTP/1 `MaxBytesReader` baseline (Go `1.26.11`/`1.27.4+`) and `x/net/html` scope (`v0.62.0`). It also checks reviewed gRPC `v1.83.2+` and go-jose/v4 `v4.1.6+` baselines; go-jose/v3 has no reviewed JWK fix. Missing, prerelease, conflicting or local/forked replacements never pass. The advisories concern HTTP/2 frames, conditional path authorization/xDS and untrusted JWE/JWK parsing. Module presence does not establish node exploitability; check actual call paths. [gRPC advisory](https://github.com/grpc/grpc-go/security/advisories/GHSA-vp52-pcj8-j9qc), [JOSE advisory](https://github.com/go-jose/go-jose/security/advisories/GHSA-mgcc-cww5-fp2q).
- The [December Go security update](https://groups.google.com/g/golang-announce/c/m-SiZ8ZdQyI) covers HTTPS proxies, IDNA, JSON decoding, multipart, media type parsing and reverse proxying. `sb doctor` checks Go `1.26.12` / `1.27.5+` and `x/net v0.64.0` ([IDNA](https://pkg.go.dev/vuln/GO-2026-7051), [HTTP/2](https://pkg.go.dev/vuln/GO-2026-7052)) independently. Review actual build flags and code paths.
- `sb doctor` reads the systemd main PID and `/proc` to report RSS, open descriptors and TCP states. It flags descriptor use at 80% of the soft limit, or at least 100 combined `FIN-WAIT-2` and `CLOSE-WAIT` sockets matching or exceeding the established count. Compare samples over time. One sample cannot confirm the leak reported in [#4780](https://github.com/SagerNet/sing-box/issues/4780). Inaccessible or failed samples remain unverified.
- Checksum-verified official Windows and Linux amd64 copies report cloudflared `2026.12.2` meeting the Go `1.27.5`, `x/net v0.64.0`, `gRPC v1.83.2` and `go-jose/v4 v4.1.6` baselines; sing-box `1.14.12` upgraded to Go `1.26.12` (with the `http2legacy` build tag), while `x/net v0.58.0`, `gRPC v1.79.1` and `go-jose/v4 v4.1.3` remain below reviewed baselines; Caddy `2.11.9` still reports Go `1.27.3` / `x/net v0.60.0` / `go-jose/v3 v3.0.5`. Verify other platforms/custom builds independently. Component versions, omitted native metadata and passing compatibility tests do not establish full security acceptance; no automatic recompilation, protocol disabling or service restart occurs.
- Caddy uses read-only `build-info`, sing-box uses `version`. Missing data, custom replacements and prerelease toolchains are unverified, not passed. Use `go version -m <binary-copy>` on an isolated development machine to complete missing metadata; server-side Go installation is not required. Doctor never invokes Go automatically, avoiding toolchain downloads, telemetry and cache writes. This is not a full vulnerability scanner.
- Doctor separately checks the [eMudhra Go patch baseline](https://go.dev/blog/emudhra-incident): Go `1.26.10` or `1.27.3+`. HTTP/2 and certificate-distrust fixes are independent checks. Review system/custom CA stores and application-bundled roots using distributor/application guidance. Download metadata and digests use HTTPS; same-channel SHA-256 is not a replacement for a trusted TLS path. Doctor does not modify trust stores or probe the network; a successful browser/curl mitigation test does not prove other applications are protected.
- The sing-box 1.15 [`certificate_sha256`](https://sing-box.sagernet.org/configuration/shared/tls/#certificate_sha256) field pins the whole DER certificate, unlike the existing public-key SPKI pin. Version 1.14 guidance retains `certificate_public_key_sha256`; no premature field or invented URI parameter is emitted. Adoption requires a stable release and verified client mapping.

---

## 5. Repository Structure (Developer)

See the [architecture guide](docs/ARCHITECTURE.md) for module boundaries, initialization rules, tests and measured performance.

```text
.
├─ install.sh                         # one-click installer and bootstrap entry
├─ sing-box.sh                        # installed CLI entry; loads src/init.sh
├─ README.md                          # Chinese documentation
├─ README.en.md                       # English documentation
├─ CONTRIBUTING.md                    # contribution and development rules
├─ docs
│  └─ VPS_REGRESSION.md               # real VPS regression checklist
├─ scripts                           # lint, test, structure and benchmark entry points
│  ├─ lint.sh
│  ├─ test.sh
│  ├─ benchmark-doctor.sh
│  └─ check-*.sh
├─ tests
│  ├─ unit/                          # focused unit tests
│  ├─ integration/                   # production generator, rollback and real core
│  ├─ fixtures/                      # deterministic test inputs
│  └─ e2e/                           # real VPS smoke and CLI regression
├─ .github
│  └─ workflows
│     ├─ lint.yml                     # GitHub Actions: Shell Lint
│     └─ release.yml                  # GitHub Actions: Auto Release
└─ src
   ├─ init.sh                         # initializes paths, runtime state, and core loading
   ├─ core.sh                         # module loading order and compatibility wrappers
   ├─ utils.sh                        # shared helper loader for install/runtime flows
   ├─ help.sh                         # help/about output
   ├─ caddy.sh                        # Caddy configuration generation and maintenance
   ├─ import.sh                       # external configuration import
   ├─ lib                             # shared libraries used by installer and runtime
   │  ├─ crypto.sh                    # UUID and Reality keypair helpers
   │  ├─ download.sh                  # GitHub Release metadata and SHA-256 verification
   │  ├─ firewall.sh                  # firewall port tracking and cleanup
   │  ├─ fs.sh                        # safe file/dir operations and manifest helpers
   │  ├─ json.sh                      # jq writes and config validation helpers
   │  ├─ manifest.sh                  # install manifest read/write helpers
   │  ├─ net.sh                       # IP, port checks, and port allocation
   │  ├─ systemd.sh                   # systemd service writes and cleanup
   │  └─ tunnel.sh                    # Cloudflare Tunnel helpers
   └─ core                            # business core split by responsibility
      ├─ admin
      │  ├─ dispatch.sh               # unified CLI/menu command dispatch
      │  ├─ menu.sh                   # main menu rendering and input
      │  ├─ menu_actions.sh           # menu choice to command mapping
      │  ├─ uninstall.sh              # complete uninstall flow
      │  └─ update.sh                 # transactional core/script/caddy/cloudflared updates
      ├─ domain
      │  ├─ cli.sh                    # sb domain subcommands
      │  ├─ health.sh                 # DNS/TCP/TLS health checks and cache
      │  ├─ pick.sh                   # Reality SNI auto-pick
      │  ├─ pool.sh                   # built-in/custom/disabled pool merge
      │  └─ store.sh                  # local domain-pool file initialization
      ├─ env
      │  ├─ defaults.sh               # protocols, change actions, built-in Reality domains
      │  └─ status.sh                 # read-only runtime status probes
      ├─ node
      │  ├─ add.sh                    # add-node main flow
      │  ├─ create.sh                 # sing-box JSON config writing
      │  ├─ protocol.sh               # write-side parameter normalization
      │  ├─ build.sh                  # safe JSON serialization
      │  ├─ delete.sh                 # node config deletion
      │  ├─ change.sh                 # change-node main flow
      │  ├─ add/prepare.sh            # add-node parameter preparation
      │  └─ change/actions.sh         # port/key/SNI and other change actions
      ├─ query
      │  ├─ info.sh                   # node information display
      │  ├─ parse.sh                  # config reading and field parsing
      │  ├─ read.sh                   # single-pass field reading and protocol metadata
      │  ├─ tls_pin.sh                # TLS certificate pinning hints
      │  └─ url.sh                    # URL/QR/all-node output
      ├─ runtime
      │  ├─ cron.sh                   # automatic maintenance tasks
      │  ├─ doctor.sh                 # system diagnostics
      │  ├─ doctor/                   # diagnostics grouped by responsibility
      │  ├─ bootstrap.sh              # explicit TLS and service prerequisites
      │  ├─ manifest.sh               # install manifest display
      │  ├─ rollback.sh               # snapshot rollback
      │  ├─ service.sh                # service start/stop/restart
      │  └─ snapshot.sh               # snapshot create/list helpers
      ├─ sub/generate.sh              # subscription generation
      ├─ ui
      │  ├─ output.sh                 # output, lists, pause, footer
      │  └─ prompt.sh                 # protocol/config/common prompts
      ├─ utils
      │  ├─ bbr.sh                    # BBR enablement
      │  ├─ dns.sh                    # DNS settings
      │  ├─ download.sh               # version lookup and downloads
      │  └─ log.sh                    # log viewing
      └─ validate/input.sh            # domain, port, UUID, and path validation
```

### 5.1 Module Responsibility Quick Map

- `src/core/domain/`: Reality domain pool, weights, health checks, auto-pick
- `src/core/runtime/`: diagnostics, snapshots, rollback, service, cron
- `src/core/query/`: config parsing, node display, URL/QR output, client TLS pinning hints
- `src/core/node/`: node add/change/delete flows
- `src/core/admin/`: menu rendering, menu action mapping, CLI dispatch, update, uninstall
- `src/core/env/`: constants, protocol lists, defaults
- `src/core/ui/`: output, interactive prompts, pause, footer
- `src/core/validate/`: input and port validation
- `src/core/sub/`: subscription generation
- `src/lib/`: shared install-time and runtime helper libraries
- `src/core/utils/`: runtime utility helpers for download, BBR, logs, and DNS

Notes:

- Legacy numbered modules have been removed. `src/core.sh` now loads directory-based modules directly.
- The menu and command layers are separated: `menu.sh` only renders and reads choices, `menu_actions.sh` maps choices to commands, and `dispatch.sh` executes commands.
- Add new behavior under the closest responsibility-based module instead of creating another large all-in-one file.

---

## 6. Execution Flow (Fastest Way to Understand)

For `sb add reality`, the call chain is:

1. `sing-box.sh` receives CLI args
2. `src/init.sh` initializes runtime variables and loads core
3. `src/core.sh` loads modules and compatibility wrappers
4. `src/core/admin/dispatch.sh` dispatches the command
5. `src/core/node/` handles write path
6. `src/core/query/` handles render/URL path

Rule of thumb:

- Dispatch in `src/core/admin/dispatch.sh`
- Write logic in `src/core/node/`
- Read/display logic in `src/core/query/`
- Keep concerns separated in PRs

---

## 7. New Contributor Workflow (Recommended)

### 7.1 First Read Order

1. `README.md`
2. `CONTRIBUTING.md`
3. `src/core/README.md`
4. `src/core/admin/dispatch.sh`
5. Target module (`src/core/node/`, `src/core/query/`, etc.)

### 7.2 First Change Pattern

Example: changing Reality add behavior

1. Check command routing in `src/core/admin/dispatch.sh`
2. Edit input/write logic under `src/core/node/`
3. Sync render and URL under `src/core/query/`
4. Update defaults under `src/core/env/` if needed
5. Update docs in `src/help.sh`

### 7.3 Local Checks

Full development tests require Node.js 18+, Bash, jq, OpenSSL and the pinned ShellCheck/shfmt versions. Node is a development-fixture dependency, not a VPS runtime requirement.

```bash
bash scripts/lint.sh
bash scripts/check-release.sh
bash tests/integration/test-sing-box-release.sh
bash tests/e2e/smoke.sh
bash tests/e2e/regression-cli.sh
# Optional on test host:
bash tests/e2e/smoke-reality.sh
```

`test-sing-box-release.sh` downloads and verifies the currently recommended stable core, then checks DNS migration output and representative node configurations; it requires GitHub Release access. `smoke-reality.sh` creates and removes Reality test nodes; run it on test environments only.

The opt-in `bash tests/integration/test-upstream-runtime.sh` uses temporary files and loopback listeners to check production Caddy configs and 65-second idle streams, VMess/VLESS smux/yamux/h2mux concurrency, WS fragmentation with ping/pong, pipelined/reused TCP DNS, and Reality EOF. A development fixture directly reads embedded dependencies from verified modern Go PE/ELF copies without executing Go or the inspected file; unsupported, missing, corrupt or ambiguous data remains unverified. This reader is not part of server-side doctor. DNS checks permit bounded retries and report request counts, without zero-retry or throughput claims. Linux CI sets `UPSTREAM_CLOUDFLARED_ISOLATED=1` to check HTTP/2 SETTINGS and synthetic credential non-disclosure against a fake edge in a separate network namespace; this needs `sudo`, `unshare` and `ip` and creates no public tunnel. Windows skips that Linux subtest and cannot replace Linux CI acceptance. `UPSTREAM_REALITY_REQUIRE_FIXED=1` enables strict fix acceptance, which still fails with official `1.14.9`.
Full VPS regression steps are documented in [docs/VPS_REGRESSION.md](./docs/VPS_REGRESSION.md).

For read-only CLI checks:

```bash
bash tests/e2e/regression-cli.sh
```

`regression-cli.sh` also runs `NO_COLOR=1 sb doctor`, `sb manifest`, and `sb dry-run uninstall` to ensure diagnostics, manifest display, and uninstall preview work in real environments. Regular `sb doctor` prints a terminal color sample and checks protocol credentials, TLS files, and certificate-pin readiness. The regression script samples one `info/url` export for each protocol and transport combination.

On a disposable VPS where snapshot creation is allowed:

```bash
ALLOW_WRITES=1 bash tests/e2e/regression-cli.sh
```

---

## 8. Reality Domain Pool Development Notes

`src/core/domain/` provides:

1. Pool aggregation: built-in + custom domains
2. Weighted selection: high weight has higher chance
3. Health probing: DNS / TCP443 / TLS handshake (degrades by available tools)
4. Recent avoidance: reduce repeated SNI reuse

Data files are stored under `$is_sh_dir` (usually `/etc/sing-box/sh`):

- `domain_custom.list`
- `domain_disabled.list`
- `domain_health.cache`
- `domain_recent.list`

If you extend selection strategy, prioritize adding it under `src/core/domain/` instead of scattering logic in query/write modules.

---

## 9. CI, Release, and Versioning

### 9.1 CI

- Workflow: `.github/workflows/lint.yml`
- Checks: `shellcheck` + `shfmt` + structure/share-link/release checks + real configuration validation with the recommended sing-box core

### 9.2 Release

- Workflow: `.github/workflows/release.yml`
- Version source: `is_sh_ver` in `src/init.sh`
- Version format: `vYY.M.D`, using a two-digit year and month/day without leading zeros, for example `v26.7.15`
- Publish at most one version per day; combine same-day changes into the same release notes before publishing
- Release body source: the matching version's `### 主要变化` section in `RELEASE_NOTES.md`
- Auto-release runs when version tag is new

Before release, verify:

1. `is_sh_ver` is updated
2. `RELEASE_NOTES.md` contains `### 主要变化` for the target version
3. `bash scripts/check-release.sh` passes
4. local lint/smoke checks pass
5. README/help docs reflect behavior
6. VPS regression checklist has been run as appropriate for the risk level

To verify that a new release tag does not already exist locally before publishing:

```bash
RELEASE_CHECK_STRICT_TAG=1 bash scripts/check-release.sh
```

---

## 10. Where to Edit for Common Dev Tasks

### Add a new command

- Routing: `src/core/admin/dispatch.sh`
- Help docs: `src/help.sh`
- Optional wrapper: `src/core.sh`

### Add/change protocol fields

- Defaults: `src/core/env/`
- Write path: `src/core/node/`
- Display/URL path: `src/core/query/`
- Validation: `src/core/validate/`

### Change runtime behavior

- Service/cron operations: `src/core/runtime/`
- Service templates: `src/lib/systemd.sh`
- Download logic: `src/core/utils/download.sh`

---

## 11. FAQ (Developer View)

### Q1: I changed a command but it does not show up.

Check command dispatch in `src/core/admin/dispatch.sh` and wrapper exposure in `src/core.sh`.

### Q2: Config is correct but URL output is wrong.

Write logic is under `src/core/node/`; URL rendering is under `src/core/query/`. Both may require updates.

### Q3: Lint passes but runtime fails.

This project depends on runtime tools (`jq`, `openssl`, `timeout`, etc.). Validate on a real Linux host.

### Q4: I want to disable one Reality domain quickly.

```bash
sb domain del example.com
```

For built-in domains, this writes to disable list without source edits.

---

## 12. Security and Ops Reminders

- Do not run unknown scripts on production hosts
- Keep HTTPS certificate validation and SHA-256 verification enabled for official component downloads; do not restore `--no-check-certificate`
- Double-check changes touching `rm -rf`, `systemctl disable`, or `crontab -`
- In PRs, include risk and rollback notes for operational changes

---

## 13. Contribution and Acknowledgements

<table>
  <tr>
    <td align="center" width="260" valign="top" nowrap>
      <a href="https://github.com/LuoPoJunZi">
        <img src="https://github.com/LuoPoJunZi.png?size=96" width="72" alt="LuoPoJunZi"><br>
        <strong>LuoPoJunZi</strong>
      </a><br>
      <sub>sing-box project maintainer</sub>
    </td>
    <td align="center" width="260" valign="top" nowrap>
      <a href="https://github.com/233boy/sing-box">
        <img src="https://github.com/233boy.png?size=96" width="72" alt="233boy"><br>
        <strong>233boy</strong>
      </a><br>
      <sub>Original upstream sing-box script author</sub>
    </td>
  </tr>
</table>

- Contribution guide: [CONTRIBUTING.md](./CONTRIBUTING.md)
- Upstream core: `SagerNet/sing-box`
- This project is a refactor/extension built on the 233boy ecosystem
- License: GPL v3
