#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"
if [[ ${1:-} == --help ]]; then
    echo 'Opt-in verified Caddy/core/cloudflared checks; loopback only, no host services.'
    echo 'Requires Node >= 18, jq, curl, tar. Optional verified CADDY_BIN, SING_BOX_CORE_BIN, CLOUDFLARED_BIN.'
    echo 'UPSTREAM_REALITY_REQUIRE_FIXED=1 turns the known upstream fallback failure into a hard failure.'
    exit 0
fi
[[ $# -eq 0 ]] || {
    echo 'Unknown option; use --help' >&2
    exit 1
}
for cmd in node jq curl tar; do command -v "$cmd" > /dev/null || {
    echo "Missing $cmd" >&2
    exit 1
}; done
. src/lib/version.sh
. src/core/runtime/doctor/build.sh
. src/lib/download.sh
. src/core/utils/download.sh
tmp_dir=$(mktemp -d)
trap 'rm -rf -- "$tmp_dir"' EXIT
warn() { printf '%s\n' "$*" >&2; }
# Adapt the shared verified downloader without adding wget to this opt-in test.
_wget() {
    local url='' output='' timeout=60
    while (($#)); do
        case $1 in
            -q) shift ;;
            -t) shift 2 ;;
            -T)
                timeout=$2
                shift 2
                ;;
            -O)
                output=$2
                shift 2
                ;;
            https://*)
                url=$1
                shift
                ;;
            *) return 1 ;;
        esac
    done
    [[ $url && $output ]] || return 1
    curl --fail --silent --show-error --location --retry 3 --max-time "$timeout" "$url" --output "$output"
}
case $(uname -m) in
    x86_64 | amd64) arch=amd64 ;;
    arm64 | aarch64) arch=arm64 ;;
    *)
        echo 'Unsupported test architecture' >&2
        exit 1
        ;;
esac
case $(uname -s) in
    Linux) platform=linux ;;
    *)
        [[ ${CADDY_BIN:-} && ${SING_BOX_CORE_BIN:-} && ${CLOUDFLARED_BIN:-} ]] || {
            echo 'Outside Linux, provide all three verified local binaries.' >&2
            exit 1
        }
        platform=local
        ;;
esac
if [[ -z ${CADDY_BIN:-} ]]; then
    mkdir "$tmp_dir/caddy"
    caddy_version=$(caddy_recommended_stable_version)
    download_verified_release_asset caddyserver/caddy "v$caddy_version" "caddy_${caddy_version}_${platform}_${arch}.tar.gz" "$tmp_dir/caddy.tar.gz"
    download_tar_paths_safe "$tmp_dir/caddy.tar.gz"
    tar zxf "$tmp_dir/caddy.tar.gz" -C "$tmp_dir/caddy"
    CADDY_BIN="$tmp_dir/caddy/caddy"
fi
if [[ -z ${SING_BOX_CORE_BIN:-} ]]; then
    mkdir "$tmp_dir/core"
    core_version=$(sing_box_recommended_stable_version)
    download_verified_release_asset SagerNet/sing-box "v$core_version" "sing-box-${core_version}-${platform}-${arch}.tar.gz" "$tmp_dir/core.tar.gz"
    download_tar_paths_safe "$tmp_dir/core.tar.gz"
    tar zxf "$tmp_dir/core.tar.gz" --strip-components 1 -C "$tmp_dir/core"
    SING_BOX_CORE_BIN="$tmp_dir/core/sing-box"
fi
if [[ -z ${CLOUDFLARED_BIN:-} ]]; then
    download_verified_release_asset cloudflare/cloudflared "$(cloudflared_recommended_stable_version)" "cloudflared-${platform}-${arch}" "$tmp_dir/cloudflared"
    CLOUDFLARED_BIN="$tmp_dir/cloudflared"
fi
for binary in "$CADDY_BIN" "$SING_BOX_CORE_BIN" "$CLOUDFLARED_BIN"; do
    [[ -f $binary ]] || {
        echo "Missing binary: $binary" >&2
        exit 1
    }
    [[ $platform == local ]] || chmod +x "$binary"
done
actual=$("$CADDY_BIN" version | awk 'NR==1 {print $1}')
[[ ${actual%$'\r'} == "v$(caddy_recommended_stable_version)" ]]
actual=$("$SING_BOX_CORE_BIN" version | awk 'NR==1 {print $3}')
[[ ${actual%$'\r'} == "$(sing_box_recommended_stable_version)" ]]
actual=$("$CLOUDFLARED_BIN" --version | awk 'NR==1 {print $3}')
[[ ${actual%$'\r'} == "$(cloudflared_recommended_stable_version)" ]]
# The edge protocol flag is hidden from help in some official builds; parse it
# explicitly without running a tunnel or requiring an account/token.
"$CLOUDFLARED_BIN" tunnel --protocol http2 run --help > "$tmp_dir/tunnel-help"
echo '[upstream-runtime] cloudflared version/protocol CLI passed (no edge connection or QUIC E2E claim)'

# Report metadata risks separately from functional compatibility. A successful
# loopback fixture must not imply that old upstream build dependencies are fixed.
runtime_doctor_ok() { printf '[upstream-build] OK %s\n' "$*"; }
runtime_doctor_warn() { printf '[upstream-build] WARN %s\n' "$*"; }
runtime_doctor_info() { printf '[upstream-build] INFO %s\n' "$*"; }
for component in caddy core cloudflared; do
    case $component in
        caddy) binary=$CADDY_BIN ;;
        core) binary=$SING_BOX_CORE_BIN ;;
        cloudflared) binary=$CLOUDFLARED_BIN ;;
    esac
    if ! runtime_doctor_go_build_binary "$component" "$binary" "$component"; then
        echo "[upstream-runtime] WARN $component build security is affected/unverified; compatibility is not security acceptance"
    fi
    # Development/CI only. Read verified PE/ELF files; never invoke Go or install
    # this reader into the server-side doctor path.
    metadata_binary=$binary
    if [[ ${OSTYPE:-} == msys* ]]; then metadata_binary=$(cygpath -w "$binary"); fi
    if node tests/fixtures/go-build-info.mjs "$metadata_binary" > "$tmp_dir/build-info"; then
        if ! runtime_doctor_go_build_report "$component (embedded)" "$(cat "$tmp_dir/build-info")"; then
            echo "[upstream-runtime] WARN $component embedded dependencies need review; functionality is not security acceptance"
        fi
    else
        echo "[upstream-runtime] WARN $component embedded metadata unverified"
    fi
done

# Generate the actual production Reality shape; only loopback addresses/ports
# are substituted by the runtime fixture. No production keys/configs are read.
(
    # Runtime modules use optional shared globals; nounset is not their API.
    set +u
    . src/core/env/defaults.sh
    . src/core/node/protocol.sh
    . src/core/node/build.sh
    . tests/fixtures/node-context.sh
    get() { :; }
    get_reality_short_id() { :; }
    reality_private_key=$("$SING_BOX_CORE_BIN" generate reality-keypair | awk '$1=="PrivateKey:" {print $2}') || exit 1
    reality_private_key=${reality_private_key%$'\r'}
    [[ $reality_private_key ]] || exit 1
    fixture_node_context VLESS-REALITY
    node_prepare_protocol VLESS-REALITY || exit 1
    is_listen=127.0.0.1
    is_config_name=runtime-test
    node_build_config || exit 1
) > "$tmp_dir/reality.json"

(
    set +u
    . src/core/env/defaults.sh
    . src/core/node/protocol.sh
    . src/core/node/build.sh
    . tests/fixtures/node-context.sh
    get() { :; }
    for protocol in VLESS-WS VMess-WS; do
        fixture_node_context "$protocol" || exit 1
        node_prepare_protocol "$protocol" || exit 1
        is_listen=127.0.0.1
        path=/runtime
        node_build_config > "$tmp_dir/$protocol.json" || exit 1
    done
)

# Validate the real script's main/import/disguise and WS/H2/gRPC Caddyfiles.
# Candidate validation uses the Node fixture's private HOME/data directories.
(
    set +u
    . src/caddy.sh
    is_caddy_dir="$tmp_dir/generated-caddy"
    if [[ ${OSTYPE:-} == msys* ]]; then is_caddy_dir=$(cygpath -m "$is_caddy_dir"); fi
    is_caddy_conf="$is_caddy_dir/conf"
    is_caddyfile="$is_caddy_dir/Caddyfile"
    is_http_port=18080
    is_https_port=18443
    caddy_config new || exit 1
    [[ -s $is_caddyfile ]] || exit 1
    port=19000
    proxy_site=example.com
    for protocol in ws h2 grpc; do
        host="$protocol.runtime.invalid"
        path=/test
        [[ $protocol != grpc ]] || path='test'
        caddy_config "$protocol" || exit 1
        caddy_config proxy || exit 1
        [[ -s $is_caddy_site_file.add ]] || exit 1
        ((port += 1))
    done
)
export CADDY_BIN SING_BOX_CORE_BIN CLOUDFLARED_BIN
UPSTREAM_TEST_DIR=$tmp_dir
if [[ ${OSTYPE:-} == msys* ]]; then
    CADDY_BIN=$(cygpath -w "$CADDY_BIN")
    SING_BOX_CORE_BIN=$(cygpath -w "$SING_BOX_CORE_BIN")
    CLOUDFLARED_BIN=$(cygpath -w "$CLOUDFLARED_BIN")
    UPSTREAM_TEST_DIR=$(cygpath -w "$tmp_dir")
fi
export UPSTREAM_TEST_DIR
node tests/fixtures/upstream-runtime.mjs
if [[ ${UPSTREAM_CLOUDFLARED_ISOLATED:-} == 1 ]]; then
    [[ $platform == linux ]] || {
        echo 'Isolated cloudflared wire checks require Linux' >&2
        exit 1
    }
    # Downloads happen outside the namespace. Only loopback is enabled inside;
    # even incidental DNS/version checks cannot reach a public network.
    sudo -n unshare --net -- bash -c 'ip link set lo up && exec node "$@"' bash \
        "$ROOT_DIR/tests/fixtures/cloudflared-isolated.mjs" "$CLOUDFLARED_BIN" "$SING_BOX_CORE_BIN" "$tmp_dir"
fi
