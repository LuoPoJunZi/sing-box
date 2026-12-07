#!/usr/bin/env bash
set -eo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"
is_sh_dir="$ROOT_DIR"

. src/lib/fs.sh
. src/core/env/defaults.sh
. src/core/validate/input.sh
. src/core/query/uri.sh
. src/core/query/tls_pin.sh
. src/core/query/parse.sh
. src/core/query/read.sh
. src/core/query/info.sh
. src/core/node/protocol.sh
. src/core/node/build.sh
. src/core/node/create.sh
. src/core/node/delete.sh
. src/core/node/change.sh
. src/core/node/add.sh

tmp_dir=$(mktemp -d)
trap 'rm -rf -- "$tmp_dir"' EXIT

fail() {
    echo "[node-change] $*" >&2
    exit 1
}

is_core=sing-box
is_core_name=sing-box
is_core_dir="$tmp_dir/etc"
is_conf_dir="$is_core_dir/conf"
is_config_json="$is_core_dir/config.json"
is_caddy_dir="$tmp_dir/caddy"
is_caddy_conf="$is_caddy_dir/managed"
is_tls_cer="$tmp_dir/tls.cer"
is_tls_key="$tmp_dir/tls.key"
is_http_port=80
is_https_port=443
is_default_https_port=443
is_dont_test_host=1

mkdir -p "$is_conf_dir" "$is_caddy_conf"
printf '{}\n' > "$is_config_json"
printf 'cert\n' > "$is_tls_cer"
printf 'key\n' > "$is_tls_key"

msg() { :; }
warn() { :; }
_green() { printf '%s' "$*"; }
ui_style() { printf '%s' "$2"; }
ui_key() { printf '%s' "$*"; }
ui_link() { printf '%s' "$*"; }
footer_msg() { :; }
is_test() { validate_is_test "$@"; }
is_port_used() { validate_is_port_used "$@"; }
err() {
    echo "[node-change:err] $*" >&2
    return 1
}
get() {
    case $1 in
        install-caddy | reinstall | test-run) : ;;
        *) query_get "$@" ;;
    esac
}
create() {
    case $1 in
        caddy) return 0 ;;
        *) write_create "$@" ;;
    esac
}
info() { query_info "$@"; }
add() { write_add "$@"; }
change() { write_change "$@"; }
snapshot_ensure() { :; }
manage() { :; }
systemctl() { :; }
remove_cftunnel_token() { :; }
get_ip() { ip="203.0.113.10"; }
next_port=31000
get_port() {
    ((next_port++))
    tmp_port=$next_port
}
next_uuid=10
get_uuid() {
    ((next_uuid++))
    printf -v tmp_uuid '11111111-1111-1111-1111-%012d' "$next_uuid"
}
get_pbk() {
    is_private_key='AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA='
    is_public_key='BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB='
}
get_reality_short_id() { is_short_id='1a2b3c4d'; }
domain_pick_for_reality() { printf 'www.microsoft.com\n'; }
runtime_ensure_tls() { return 0; }
query_tls_pin_prepare() {
    tls_pin_checked=1
    tls_pin_cert_sha256_hex='0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef'
    tls_pin_pubkey_sha256_b64='AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA='
}
node_commit_config() {
    local kind=$1 content=$2 name=${3:-} previous=${4:-}
    [[ $kind == node ]] || return 1
    printf '%s\n' "$content" > "$is_conf_dir/$name"
    if [[ $previous && $previous != "$name" ]]; then
        rm -f -- "$is_conf_dir/$previous"
    fi
}

# 1. CFtunnel change host, uuid auto, and port rejection (even with is_caddy=1).
(
    is_caddy=1
    cf_domain='cf1.example.com'
    custom_remark='home-nas'
    port=20500
    uuid='11111111-1111-1111-1111-000000000001'
    is_config_name="CFtunnel-${custom_remark}-${cf_domain}.json"
    is_listen='127.0.0.1'
    node_prepare_protocol CFtunnel
    node_build_config > "$is_conf_dir/$is_config_name"
    unset cf_domain custom_remark port uuid is_config_name is_listen

    write_change "CFtunnel-home-nas-cf1.example.com.json" host "cf2.example.com"
    [[ -f $is_conf_dir/CFtunnel-home-nas-cf2.example.com.json ]] || fail "CFtunnel host change lost file naming"
    [[ ! -e $is_conf_dir/CFtunnel-home-nas-cf1.example.com.json ]] || fail "CFtunnel old config remained after host change"
    jq -e '.inbounds[0] | .type == "vless" and .listen == "127.0.0.1" and .listen_port == 20500 and .transport.headers.host == "cf2.example.com"' \
        "$is_conf_dir/CFtunnel-home-nas-cf2.example.com.json" > /dev/null || fail "CFtunnel host change corrupted JSON"

    write_change "CFtunnel-home-nas-cf2.example.com.json" id auto
    [[ -f $is_conf_dir/CFtunnel-home-nas-cf2.example.com.json ]] || fail "CFtunnel uuid change changed filename"
    new_cf_uuid=$(jq -r '.inbounds[0].users[0].uuid' "$is_conf_dir/CFtunnel-home-nas-cf2.example.com.json")
    [[ $new_cf_uuid != '11111111-1111-1111-1111-000000000001' && -n $new_cf_uuid ]] || fail "CFtunnel uuid did not update"

    if (write_change "CFtunnel-home-nas-cf2.example.com.json" port 20501 2> /dev/null); then
        fail "CFtunnel port change was allowed when is_caddy=1"
    fi

    # Protocol switch: CFtunnel -> VLESS-REALITY must clear host/is_no_auto_tls and bind ::.
    write_change "CFtunnel-home-nas-cf2.example.com.json" new reality
    [[ -f $is_conf_dir/VLESS-REALITY-home-nas-20500.json ]] || fail "CFtunnel -> Reality did not rename cleanly"
    jq -e '.inbounds[0] | .listen == "::" and .tls.reality.enabled == true and (.transport == null)' \
        "$is_conf_dir/VLESS-REALITY-home-nas-20500.json" > /dev/null || fail "CFtunnel -> Reality leaked CFtunnel transport/listen"
) || exit 1

# 2. AnyTLS port/sni change and Reality -> AnyTLS switch preserve AnyTLS identity.
rm -f -- "$is_conf_dir"/*.json
(
    custom_remark='edge'
    port=21443
    uuid='11111111-1111-1111-1111-000000000002'
    is_servername='www.apple.com'
    is_config_name="AnyTLS-${custom_remark}-${port}.json"
    is_listen='::'
    node_prepare_protocol AnyTLS
    node_build_config > "$is_conf_dir/$is_config_name"
    unset custom_remark port uuid is_servername is_config_name is_listen

    write_change "AnyTLS-edge-21443.json" port 21444
    [[ -f $is_conf_dir/AnyTLS-edge-21444.json ]] || fail "AnyTLS port change changed protocol prefix"
    [[ ! -e $is_conf_dir/AnyTLS-edge-21443.json ]] || fail "AnyTLS old file remained after port change"

    write_change "AnyTLS-edge-21444.json" sni "www.cloudflare.com"
    [[ -f $is_conf_dir/AnyTLS-edge-21444.json ]] || fail "AnyTLS sni change changed filename"
    jq -e '.inbounds[0].tls.server_name == "www.cloudflare.com"' "$is_conf_dir/AnyTLS-edge-21444.json" > /dev/null || fail "AnyTLS sni did not update"

    custom_remark='rel'
    port=22443
    uuid='11111111-1111-1111-1111-000000000003'
    is_config_name="VLESS-REALITY-${custom_remark}-${port}.json"
    is_listen='::'
    node_prepare_protocol VLESS-REALITY
    node_build_config > "$is_conf_dir/$is_config_name"
    unset custom_remark port uuid is_config_name is_listen

    write_change "VLESS-REALITY-rel-22443.json" new AnyTLS
    [[ -f $is_conf_dir/AnyTLS-rel-22443.json ]] || fail "Reality -> AnyTLS did not produce AnyTLS config"
    jq -e '.inbounds[0].tls.reality.enabled == true' "$is_conf_dir/AnyTLS-rel-22443.json" > /dev/null || fail "Reality -> AnyTLS lost reality TLS"
) || exit 1

# 3. fix-all sequential loop must not leak is_use_tls or is_tcp_http across nodes.
rm -f -- "$is_conf_dir"/*.json
(
    is_caddy=1
    host='tls.example.com'
    custom_remark='tls1'
    port=23001
    uuid='11111111-1111-1111-1111-000000000004'
    path='/ws1'
    is_config_name="VLESS-WS-TLS-${custom_remark}-${host}.json"
    is_listen='127.0.0.1'
    node_prepare_protocol VLESS-WS-TLS
    node_build_config > "$is_conf_dir/$is_config_name"
    printf 'tls.example.com:443 {\n}\n' > "$is_caddy_conf/tls.example.com.conf"
    unset host custom_remark port uuid path is_config_name is_listen

    custom_remark='http1'
    port=23002
    uuid='11111111-1111-1111-1111-000000000005'
    is_config_name="VMess-HTTP-${custom_remark}-${port}.json"
    is_listen='::'
    node_prepare_protocol VMess-HTTP
    node_build_config > "$is_conf_dir/$is_config_name"
    unset custom_remark port uuid is_config_name is_listen

    custom_remark='rel2'
    port=23003
    uuid='11111111-1111-1111-1111-000000000006'
    is_config_name="VLESS-REALITY-${custom_remark}-${port}.json"
    node_prepare_protocol VLESS-REALITY
    node_build_config > "$is_conf_dir/$is_config_name"
    unset custom_remark port uuid is_config_name

    custom_remark='any2'
    port=23004
    uuid='11111111-1111-1111-1111-000000000007'
    is_config_name="AnyTLS-${custom_remark}-${port}.json"
    node_prepare_protocol AnyTLS
    node_build_config > "$is_conf_dir/$is_config_name"
    unset custom_remark port uuid is_config_name

    custom_remark='ss1'
    port=23005
    ss_method='aes-128-gcm'
    ss_password='secret-password'
    is_config_name="Shadowsocks-${custom_remark}-${port}.json"
    node_prepare_protocol Shadowsocks
    node_build_config > "$is_conf_dir/$is_config_name"
    unset custom_remark port ss_method ss_password is_config_name

    is_dont_auto_exit=1
    for v in VLESS-WS-TLS-tls1-tls.example.com.json VMess-HTTP-http1-23002.json VLESS-REALITY-rel2-23003.json AnyTLS-any2-23004.json Shadowsocks-ss1-23005.json; do
        write_change "$v" full
    done
    is_dont_auto_exit=

    jq -e '.inbounds[0] | .type == "vmess" and .transport.type == "http" and (.tls == null)' \
        "$is_conf_dir/VMess-HTTP-http1-23002.json" > /dev/null || fail "fix-all corrupted VMess-HTTP"
    jq -e '.inbounds[0] | .type == "vless" and .tls.reality.enabled == true and (.transport == null)' \
        "$is_conf_dir/VLESS-REALITY-rel2-23003.json" > /dev/null || fail "fix-all leaked transport into VLESS-REALITY"
    [[ -f $is_conf_dir/AnyTLS-any2-23004.json ]] || fail "fix-all lost AnyTLS filename"
    jq -e '.inbounds[0] | .type == "shadowsocks" and (.tls == null) and (.transport == null)' \
        "$is_conf_dir/Shadowsocks-ss1-23005.json" > /dev/null || fail "fix-all leaked tls/transport into Shadowsocks"
) || exit 1

# 4. Exact filename selection on substring ambiguity & is_https_port reset across TLS nodes.
rm -f -- "$is_conf_dir"/*.json "$is_caddy_conf"/*.conf
(
    is_caddy=1
    is_default_https_port=443
    is_https_port=443

    printf '{"inbounds":[{"type":"trojan","listen_port":24001,"users":[{"password":"p1"}]}]}\n' > "$is_conf_dir/Trojan-hk-443.json"
    printf '{"inbounds":[{"type":"vmess","listen_port":24002,"users":[{"uuid":"11111111-1111-1111-1111-000000000008"}],"transport":{"type":"ws","path":"/a","headers":{"host":"a.example.com"}}}]}\n' \
        > "$is_conf_dir/VMess-WS-TLS-Trojan-hk-443.json"
    printf 'a.example.com:8443 {\n}\n' > "$is_caddy_conf/a.example.com.conf"
    printf '{"inbounds":[{"type":"vless","listen_port":24003,"users":[{"uuid":"11111111-1111-1111-1111-000000000009"}],"transport":{"type":"ws","path":"/b","headers":{"host":"noauto.example.com"}}}]}\n' \
        > "$is_conf_dir/VLESS-WS-TLS-b-noauto.example.com.json"

    # Interactive-mode guard: exact match must pick Trojan-hk-443.json without calling ask().
    ask() { fail "get file prompted despite exact filename match"; }
    get file "Trojan-hk-443.json"
    [[ $is_config_file == "Trojan-hk-443.json" ]] || fail "exact file match selected $is_config_file"
    get file "Trojan-hk-443"
    [[ $is_config_file == "Trojan-hk-443.json" ]] || fail "exact file stem match selected $is_config_file"

    # Custom :8443 Caddy site must not leak port 8443 into subsequent no-auto-tls node.
    is_dont_show_info=1
    is_protocol=
    query_info "VMess-WS-TLS-Trojan-hk-443.json"
    vmess_json=$(printf '%s' "${is_url#vmess://}" | base64 -d)
    jq -e '.port == "8443"' <<< "$vmess_json" > /dev/null || fail "custom Caddy port 8443 not reflected in URL: $vmess_json"

    is_protocol=
    query_info "VLESS-WS-TLS-b-noauto.example.com.json"
    [[ $is_url == *'@noauto.example.com:443?'* ]] || fail "stale Caddy port 8443 leaked into no-auto-tls URL: $is_url"
) || exit 1

echo "[node-change] ok"
