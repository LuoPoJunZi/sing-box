#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

. src/lib/version.sh

compat_version="${SING_BOX_COMPAT_VERSION:-$(sing_box_recommended_stable_version)}"
compat_tag="v${compat_version#v}"
tmp_dir=$(mktemp -d)
trap 'rm -rf -- "$tmp_dir"' EXIT

fail() {
    echo "[sing-box-release] $*"
    exit 1
}

warn() {
    echo "[sing-box-release] $*" >&2
}

_wget() {
    wget "$@"
}

. src/lib/download.sh
. src/core/utils/download.sh
. src/core/utils/dns.sh

case $(uname -m) in
    amd64 | x86_64) compat_arch=amd64 ;;
    aarch64 | arm64) compat_arch=arm64 ;;
    *) fail "unsupported test architecture: $(uname -m)" ;;
esac

if [[ ${SING_BOX_CORE_BIN:-} ]]; then
    core_binary=$SING_BOX_CORE_BIN
    [[ -x $core_binary ]] || fail "SING_BOX_CORE_BIN is not executable: $core_binary"
else
    asset="sing-box-${compat_version#v}-linux-${compat_arch}.tar.gz"
    archive="$tmp_dir/$asset"
    content_dir="$tmp_dir/core"
    mkdir -p "$content_dir"
    echo "[sing-box-release] download and verify $compat_tag ($compat_arch)"
    download_verified_release_asset SagerNet/sing-box "$compat_tag" "$asset" "$archive" "sing-box $compat_tag" || fail "verified core download failed"
    [[ $download_release_tag == "$compat_tag" ]] || fail "release tag mismatch: $download_release_tag"
    download_tar_paths_safe "$archive" || fail "release archive contains unsafe paths"
    tar zxf "$archive" --strip-components 1 -C "$content_dir" || fail "release archive extraction failed"
    core_binary="$content_dir/sing-box"
    chmod +x "$core_binary"
fi

actual_version=$("$core_binary" version 2> /dev/null | awk 'NR == 1 {print $3}')
[[ $(version_normalize "$actual_version") == "${compat_version#v}" ]] || fail "core version mismatch: $actual_version"

conf_dir="$tmp_dir/conf"
mkdir -p "$conf_dir"

tls_bundle="$tmp_dir/tls.pem"
tls_key="$tmp_dir/tls.key"
tls_cert="$tmp_dir/tls.cer"
"$core_binary" generate tls-keypair example.com -m 30 > "$tls_bundle" 2> /dev/null || fail "TLS test certificate generation failed"
awk '/BEGIN PRIVATE KEY/,/END PRIVATE KEY/' "$tls_bundle" > "$tls_key"
awk '/BEGIN CERTIFICATE/,/END CERTIFICATE/' "$tls_bundle" > "$tls_cert"
[[ -s $tls_key && -s $tls_cert ]] || fail "TLS test certificate output was incomplete"
tls_key_config=$tls_key
tls_cert_config=$tls_cert
if [[ $core_binary == *.exe ]] && command -v cygpath > /dev/null 2>&1; then
    tls_key_config=$(cygpath -w "$tls_key")
    tls_cert_config=$(cygpath -w "$tls_cert")
fi

reality_output=$("$core_binary" generate reality-keypair 2> /dev/null) || fail "Reality key generation failed"
reality_private_key=$(awk '$1 == "PrivateKey:" {print $2}' <<< "$reality_output")
[[ $reality_private_key ]] || fail "Reality private key was not found"

. src/core/env/defaults.sh
. src/core/node/protocol.sh
. src/core/node/build.sh
. src/core/node/create.sh
. src/core/query/parse.sh
. tests/fixtures/node-context.sh
get() { query_get "$@"; }
get_ip() { :; }
get_reality_short_id() { :; }
err() { fail "$@"; }

# Exercise the same normalizer and serializer as sb add, in an isolated context.
for protocol in "${protocol_list[@]}" Direct; do
    (
        set +u # Production modules intentionally use optional, unset context fields.
        fixture_node_context "$protocol" || exit 1
        write_create server "$protocol" || exit 1
        jq -e '.inbounds | length == 1' <<< "$is_new_json" > /dev/null || exit 1
        printf '%s\n' "$is_new_json" > "$conf_dir/$protocol.json" || exit 1
    ) || fail "production generation failed: $protocol"
done

legacy_config="$tmp_dir/legacy.json"
modern_config="$tmp_dir/config.json"
cat > "$legacy_config" << 'EOF'
{
  "log": {"level": "warning", "timestamp": true},
  "dns": {
    "servers": [
      {"tag": "dns", "address": "https://1.1.1.1/dns-query", "address_resolver": "local"},
      {"tag": "local", "address": "local"}
    ]
  },
  "route": {"default_domain_resolver": "dns"},
  "outbounds": [{"tag": "direct", "type": "direct"}]
}
EOF

if "$core_binary" check -c "$legacy_config" > /dev/null 2>&1; then
    fail "sing-box $compat_tag unexpectedly accepted the removed legacy DNS format"
fi

dns_build_modern_config "$legacy_config" "$modern_config" || fail "legacy DNS migration failed"
jq -e '
    .dns.servers[0] == {
        tag: "dns",
        type: "https",
        server: "1.1.1.1",
        domain_resolver: "local",
        path: "/dns-query"
    }
    and .dns.servers[1] == {tag: "local", type: "local"}
' "$modern_config" > /dev/null || fail "migrated DNS structure is not the expected 1.14 format"

for node_file in "$conf_dir"/*.json; do
    "$core_binary" check -c "$modern_config" -c "$node_file" > "$tmp_dir/check.log" 2>&1 || {
        cat "$tmp_dir/check.log"
        fail "production configuration failed sing-box $compat_tag validation: ${node_file##*/}"
    }
done

# 1.14.9 rejects unsupported client authentication on Reality inbounds.
if version_is_at_least "$compat_version" 1.14.9; then
    jq '.inbounds[0].tls.client_authentication = "request"' "$conf_dir/VLESS-REALITY.json" > "$tmp_dir/conflict.json"
    if "$core_binary" check -c "$modern_config" -c "$tmp_dir/conflict.json" > "$tmp_dir/tls.log" 2>&1; then
        fail "Reality accepted incompatible TLS client authentication"
    fi
    grep -qi 'client authentication is unavailable in reality' "$tmp_dir/tls.log" || fail "unexpected TLS rejection reason"
    jq '.inbounds[0].tls.client_authentication = "request"' "$conf_dir/Trojan.json" > "$tmp_dir/standard.json"
    "$core_binary" check -c "$modern_config" -c "$tmp_dir/standard.json" || fail "valid standard TLS rejected"
    echo '[sing-box-release] TLS preflight verified against real core'
fi

# 1.14.10 removed the deprecated CCM and OCM services.
if version_is_at_least "$compat_version" 1.14.10; then
    for service_type in ccm ocm; do
        printf '{"services":[{"type":"%s","tag":"test-%s"}]}\n' "$service_type" "$service_type" > "$tmp_dir/removed-$service_type.json"
        if "$core_binary" check -c "$tmp_dir/removed-$service_type.json" > "$tmp_dir/service.log" 2>&1; then
            fail "sing-box $compat_tag unexpectedly accepted removed $service_type service"
        fi
        grep -qi "${service_type} service is removed in sing-box 1.14.10" "$tmp_dir/service.log" || fail "unexpected $service_type rejection reason"
    done
    echo '[sing-box-release] CCM/OCM removal verified against real core'
fi

# 1.14.12 strips a trailing dot before route-domain matching. This prevents
# domain/reject rules from being bypassed with an absolute DNS name.
if version_is_at_least "$compat_version" 1.14.12; then
    node tests/fixtures/route-trailing-dot.mjs "$core_binary" || fail "trailing-dot route matching regression"
    echo '[sing-box-release] trailing-dot route matching verified against real core'
fi

# Validate the complete staged config set using the real core (no services).
. src/core/node/transaction.sh
(
    set +u
    is_conf_dir="$tmp_dir/transaction-conf"
    is_config_json="$tmp_dir/transaction-main.json"
    is_core_bin="$core_binary"
    mkdir "$is_conf_dir"
    cp "$modern_config" "$is_config_json"
    node_commit_config node "$(cat "$conf_dir/Socks.json")" old.json
    node_commit_config node "$(cat "$conf_dir/Socks.json")" new.json old.json
    [[ ! -e "$is_conf_dir/old.json" && -f "$is_conf_dir/new.json" ]]
    before=$(sha256sum "$is_conf_dir/new.json")
    if node_commit_config node '{"inbounds":[{"type":"invalid-protocol"}]}' new.json new.json; then
        fail "transaction accepted invalid core config"
    fi
    [[ $(sha256sum "$is_conf_dir/new.json") == "$before" ]]
    node_commit_config main "$(cat "$modern_config")"
)
echo "[sing-box-release] ok: $compat_tag"
