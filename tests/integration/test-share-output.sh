#!/usr/bin/env bash
set -eo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

for command_name in base64 jq openssl; do
    command -v "$command_name" > /dev/null 2>&1 || {
        echo "[share-output] missing command: $command_name"
        exit 1
    }
done

tmp_dir=$(mktemp -d)
trap 'rm -rf -- "$tmp_dir"' EXIT
export MSYS2_ARG_CONV_EXCL='/CN='
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj '/CN=tls' -keyout "$tmp_dir/tls.key" -out "$tmp_dir/tls.cer" > /dev/null 2>&1

is_tls_cer="$tmp_dir/tls.cer"
. src/core/query/uri.sh
. src/core/query/tls_pin.sh
. src/core/query/info.sh

fail() {
    echo "[share-output] $*"
    exit 1
}

msg() { printf '%s\n' "$*"; }
warn() { printf '%s\n' "$*"; }
ui_style() { printf '%s' "$2"; }
ui_key() { printf '%s' "$*"; }
ui_success() { printf '%s' "$*"; }
ui_warn() { printf '%s' "$*"; }
footer_msg() { :; }

reset_case() {
    unset host path uuid password ss_method ss_password is_socks_user is_socks_pass
    unset is_short_id is_servername is_public_key net_type is_new_protocol
    unset is_caddy is_no_auto_tls is_show_all is_gen is_dont_auto_exit
    is_dont_show_info=1
    is_config_name="test.json"
    is_addr="203.0.113.10"
    port=443
    is_https_port=443
    custom_remark='测试 节点#1'
}

# v2rayN 8.0.4 InsecureNodeChecker exempts TLS/Reality on Xray VLESS and
# Trojan. Check the actual query, excluding fragments and duplicate keys.
assert_secure_transport() {
    local query=${is_url%%#*} expected=$1
    query=${query#*\?}
    [[ "&$query&" == *"&security=$expected&"* && $query != *security=*security=* ]] || fail "missing or ambiguous $expected security"
}

reset_case
is_protocol=hysteria2
net=hysteria2
password='p@ss word'
query_info
[[ $is_url == hysteria2://p%40ss%20word@203.0.113.10:443/\?* ]] || fail "Hysteria2 URI prefix mismatch"
[[ $is_url == *'pinSHA256='*'&insecure=1'* || $is_url == *'insecure=1&pinSHA256='* ]] || fail "Hysteria2 pin missing"
[[ $is_url == *'#%E6%B5%8B%E8%AF%95%20%E8%8A%82%E7%82%B9%231' ]] || fail "Hysteria2 remark encoding failed"
hysteria2_snippet=$(query_tls_pin_print_snippet hysteria2 "$is_addr")
[[ $hysteria2_snippet == *'pinSHA256'*'certificate_public_key_sha256'*'"insecure": false'* ]] || fail "Hysteria2 sing-box SPKI guidance missing"

reset_case
is_protocol=trojan
net=trojan
password='p@ss word'
query_info
assert_secure_transport tls
[[ $is_url == *'pcs='* ]] || fail "Trojan pcs missing"
[[ $is_url != *'insecure='* && $is_url != *'allowInsecure='* ]] || fail "Trojan still exports deprecated insecure fields"
[[ ${is_info_str[3]} == 'p@ss word' && ${#is_info_str[@]} -eq 7 ]] || fail "Trojan info fields split on whitespace"
trojan_snippet=$(query_tls_pin_print_snippet trojan-self-signed "$is_addr")
[[ $trojan_snippet == *'pinnedPeerCertSha256'*'certificate_public_key_sha256'*'"insecure": false'* ]] || fail "Trojan sing-box SPKI guidance missing"

reset_case
is_protocol=tuic
net=tuic
uuid='11111111-1111-1111-1111-111111111111'
password='p@ss:word'
query_info
[[ $is_url == tuic://11111111-1111-1111-1111-111111111111%3Ap%40ss%3Aword@* ]] || fail "TUIC userinfo encoding failed"
[[ $is_url == *'insecure=1&pcs='*'&congestion_control=bbr'* ]] || fail "TUIC compatibility fields, pin, or congestion control missing"
[[ $is_url != *'allow_insecure='* && $is_url != *'allowInsecure='* ]] || fail "TUIC exports redundant allowInsecure aliases"
tuic_snippet=$(query_tls_pin_print_snippet tuic "$is_addr")
[[ $tuic_snippet == *'certificate_public_key_sha256'*'"insecure": false'* ]] || fail "TUIC sing-box SPKI guidance missing"

reset_case
is_protocol=vless
net=reality
uuid='11111111-1111-1111-1111-111111111111'
is_servername='www.microsoft.com'
is_public_key='public+/key='
is_short_id='1a2b3c4d'
net_type=tcp
query_info
assert_secure_transport reality
[[ $is_url == *'security=reality'*'&pbk=public%2B%2Fkey%3D'*'&sid=1a2b3c4d'* ]] || fail "Reality fields missing"

reset_case
is_protocol=vless
net=ws
uuid='11111111-1111-1111-1111-111111111111'
host='proxy.example.com'
path='/ws path'
query_info
[[ $is_url == *'sni=proxy.example.com&host=proxy.example.com&path=%2Fws%20path'* ]] || fail "domain TLS fields missing"
[[ ${is_info_str[6]} == '/ws path' && ${#is_info_str[@]} -eq 8 ]] || fail "domain TLS info fields split on whitespace"

reset_case
is_protocol=vless
net=reality
uuid='11111111-1111-1111-1111-111111111111'
is_servername='www.microsoft.com'
is_public_key='public+/key='
is_short_id='1a2b3c4d'
net_type=http
is_new_protocol=VLESS-HTTP2-REALITY
query_info
assert_secure_transport reality
[[ ${#is_info_show[@]} -eq 10 && ${#is_info_str[@]} -eq 10 && ${is_info_str[4]} == h2 ]] || fail "Reality-H2 info fields misaligned"

for protocol in vless trojan; do
    for transport in h2 ws httpupgrade; do
        reset_case
        is_protocol=$protocol
        net=$transport
        host=proxy.example.com
        path=/test
        uuid=11111111-1111-1111-1111-111111111111
        password='test'
        query_info
        [[ $is_url == "$protocol://"* ]] || fail "wrong scheme for $protocol/$transport"
        assert_secure_transport tls
    done
done
reset_case
is_config_name=CFtunnel-test.json
is_protocol=vless
net=ws
uuid=11111111-1111-1111-1111-111111111111
host=tunnel.example.com
path=/test
query_info
[[ $is_url == vless://* ]] || fail "CFtunnel scheme"
assert_secure_transport tls

reset_case
is_protocol=shadowsocks
net=ss
ss_method='aes-128-gcm'
ss_password='p@ss:word'
query_info
ss_userinfo=${is_url#ss://}
ss_userinfo=${ss_userinfo%%@*}
[[ $ss_userinfo != *'='* && $ss_userinfo != *'+'* && $ss_userinfo != *'/'* ]] || fail "Shadowsocks userinfo is not base64url"

reset_case
is_protocol=socks
net=socks
is_socks_user='user'
is_socks_pass='p@ss:word'
query_info
socks_userinfo=${is_url#socks://}
socks_userinfo=${socks_userinfo%%@*}
[[ $socks_userinfo != *'='* && $socks_userinfo != *'+'* && $socks_userinfo != *'/'* ]] || fail "SOCKS userinfo is not base64url"

reset_case
is_protocol=vmess
net=quic
uuid='11111111-1111-1111-1111-111111111111'
is_addr='[2001:db8::1]'
query_info
vmess_json=$(printf '%s' "${is_url#vmess://}" | base64 -d)
jq -e '.add == "2001:db8::1" and .tls == "tls" and .sni == "2001:db8::1" and (has("insecure") | not) and (.pcs | test("^[0-9a-f]{64}$"))' <<< "$vmess_json" > /dev/null || fail "VMess-QUIC address or TLS pin fields missing"
vmess_snippet=$(query_tls_pin_print_snippet vmess-quic "2001:db8::1")
[[ $vmess_snippet == *'pinnedPeerCertSha256'*'certificate_public_key_sha256'*'"insecure": false'* ]] || fail "VMess-QUIC sing-box SPKI guidance missing"

reset_case
is_protocol=trojan
net=trojan
password='safe-only'
is_tls_cer="$tmp_dir/missing.cer"
query_info
[[ -z $is_url && $is_url_error == *'无法安全生成分享链接'* ]] || fail "missing pin must fail closed"

is_dont_show_info=
output=$(query_info 2>&1)
[[ $output == *'无法安全生成分享链接'* ]] || fail "sb info must explain missing pin"

. src/core/env/defaults.sh
[[ $(query_extract_remark "VLESS-REALITY-hk01-443.json" "" "443" "vless") == "hk01" ]] || fail "Reality remark extraction failed"
[[ $(query_extract_remark "VLESS-HTTP2-REALITY-my-node-1-20443.json" "" "20443" "vless") == "my-node-1" ]] || fail "Reality-H2 hyphenated remark extraction failed"
[[ $(query_extract_remark "VMess-WS-TLS-cdn-node-sub.example.com.json" "sub.example.com" "" "vmess") == "cdn-node" ]] || fail "TLS host remark extraction failed"
[[ $(query_extract_remark "CFtunnel-home-nas-nas.example.com.json" "nas.example.com" "20500" "vless") == "home-nas" ]] || fail "CFtunnel remark extraction failed"
[[ $(query_extract_remark "VLESS-REALITY-443.json" "" "443" "vless") == "luopojunzi" ]] || fail "legacy Reality filename did not default remark"
[[ $(query_extract_remark "VMess-WS-TLS-example.com.json" "example.com" "" "vmess") == "luopojunzi" ]] || fail "legacy TLS filename did not default remark"

reset_case
unset custom_remark
is_tls_cer="$tmp_dir/tls.cer"
is_config_name="VLESS-REALITY-hk01-443.json"
is_protocol=vless
net=reality
uuid='11111111-1111-1111-1111-111111111111'
is_servername='www.microsoft.com'
is_public_key='publickey'
is_short_id='1a2b3c4d'
net_type=tcp
query_info
[[ $is_url == *'#hk01' ]] || fail "query_info exported wrong remark fragment: $is_url"

echo "[share-output] ok"
