#!/usr/bin/env bash
set -eo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"
. src/lib/version.sh
. src/core/runtime/doctor.sh
. src/core/utils/compat.sh
tmp_dir=$(mktemp -d)
trap 'rm -rf -- "$tmp_dir"' EXIT
is_conf_dir="$tmp_dir/conf"
is_config_json="$tmp_dir/main.json"
mkdir "$is_conf_dir"
msg() { printf '%s\n' "$*"; }
runtime_doctor_ok() { msg "$@"; }
runtime_doctor_warn() { msg "$@"; }
runtime_doctor_info() { msg "$@"; }
runtime_doctor_fail() { msg "$@"; }
printf '%s\n' '{"inbounds":[{"type":"vmess","users":[{"uuid":"test"}]}]}' > "$is_conf_dir/valid.json"
printf '%s\n' '{"inbounds":[{"type":"vmess","users":[{}]}]}' > "$is_conf_dir/missing.json"
printf '%s' '{broken' > "$is_conf_dir/broken.json"
output=$(runtime_doctor_client_compat || true)
[[ $output == *'1 个 JSON 配置无法解析'* ]]
[[ $output == *'1 个配置缺少 UUID、密码或加密方法'* ]]
[[ $output == *'broken.json'* && $output == *'missing.json'* ]]
printf '%s\n' '{"dns":{"servers":[{"address":"local"}]}}' > "$is_config_json"
output=$(runtime_doctor_sing_box_config_compat || true)
[[ $output == *'main.json'* && $output == *'待迁移配置'* ]]
printf '%s\n' '{"inbounds":[{"tls":{"enabled":true,"reality":{"enabled":true},"client_certificate_path":"private-value"}}]}' > "$is_config_json"
if output=$(runtime_doctor_sing_box_config_compat); then exit 1; fi
[[ $output == *'main.json: Reality 与 TLS 客户端认证冲突'* && $output != *private-value* ]]
printf '%s\n' '{"services":[{"type":"ccm","tag":"c","credential_path":"private-cred"},{"type":"ocm","tag":"o","users":[{"token":"private-token"}]}]}' > "$is_config_json"
if output=$(runtime_doctor_sing_box_config_compat); then exit 1; fi
[[ $output == *'main.json: 已移除的 ccm/ocm 服务'* && $output == *'=2'* && $output != *private-cred* && $output != *private-token* ]]
# Report the reviewed upstream Reality bug only when Reality nodes exist.
printf '%s\n' '{"inbounds":[{"type":"vless","listen_port":31001,"users":[{"uuid":"test"}],"tls":{"reality":{"enabled":true,"private_key":"test","short_id":["0123abcd"],"handshake":{"server":"example.com"}},"server_name":"example.com"}}],"outbounds":[{"tag":"public_key_test"}]}' > "$is_conf_dir/reality.json"
runtime_doctor_port_listening() { return 0; }
for is_core_ver in 1.14.2 1.14.3 1.14.4 1.14.6 1.14.7 1.14.9 1.14.11 1.14.12 1.15.0-alpha.10 1.15.0-alpha.12 1.15.0-alpha.13; do
    if runtime_doctor_reality > "$tmp_dir/output"; then
        echo '[doctor-scan] reviewed Reality risk did not return a warning' >&2
        exit 1
    fi
    output=$(< "$tmp_dir/output")
    [[ $output == *'#4610'* && $output == *'尚未确认修复'* && $output == *'不重启服务'* ]]
done
for is_core_ver in 1.14.1 1.14.5 1.14.8 1.15.0 ''; do
    if runtime_doctor_reality > "$tmp_dir/output"; then
        echo '[doctor-scan] unreviewed Reality version silently passed' >&2
        exit 1
    fi
    output=$(< "$tmp_dir/output")
    [[ $output == *'#4610'* && $output == *'尚未复核'* && $output != *'存在伪装目标关闭'* ]]
done
rm "$is_conf_dir/reality.json"
is_core_ver=1.14.2
output=$(runtime_doctor_reality || true)
[[ $output == *'未发现配置'* && $output != *'#4610'* ]]

# Verify snapshot diagnostics inspect $is_sh_dir/backups directories, not nonexistent snapshots/*.tar.gz.
. src/core/runtime/snapshot.sh
is_sh_dir="$tmp_dir/sh"
output=$(runtime_doctor_snapshots)
[[ $output == *'尚未创建快照目录'* && $output != *'snapshots'* ]]
_green() { printf '%s' "$*"; }
is_core_ver=1.14.4
is_sh_ver=v26.11.10
is_snapshot_id=
runtime_snapshot_ensure doctor-test > /dev/null
output=$(runtime_doctor_snapshots)
[[ $output == *"配置快照数量: 1 ($is_sh_dir/backups)"* ]]

# Verify ss 5-column (-lnt) vs 6-column (-lntu) port listening checks and JSON-only port scan.
. src/core/runtime/doctor/system.sh
ss() {
    case $2 in
        -lnt) printf '%s\n' 'LISTEN 0 4096 [::]:31001 [::]:*' ;;
        -lntu) printf '%s\n' 'tcp LISTEN 0 4096 [::]:31001 [::]:*' ;;
    esac
}
runtime_doctor_port_listening 31001 tcp
runtime_doctor_port_listening 31001 both
if runtime_doctor_port_listening 31002 tcp; then
    echo '[doctor-scan] unexpected match on non-listening port' >&2
    exit 1
fi
unset -f ss

mkdir -p "$is_conf_dir/subdir"
printf '%s\n' '{"inbounds":[{"listen_port":31001}]}' > "$is_conf_dir/port.json"
printf '%s\n' '"listen_port": 39999' > "$is_conf_dir/subdir/ignore.txt"
printf '%s\n' '"listen_port": 38888' > "$is_conf_dir/ignore.bak"
runtime_doctor_port_listening() { return 0; }
output=$(runtime_doctor_listen_ports)
[[ $output == *'31001'* && $output != *'39999'* && $output != *'38888'* ]]

# Verify anchored UUID and 1-char path validation.
. src/core/validate/input.sh
[[ $(validate_is_test uuid '11111111-1111-1111-1111-111111111111') == '11111111-1111-1111-1111-111111111111' ]]
if [[ -n $(validate_is_test uuid 'prefix-11111111-1111-1111-1111-111111111111-suffix') ]]; then
    echo '[doctor-scan] unanchored uuid accepted' >&2
    exit 1
fi
[[ $(validate_is_test path '/a') == '/a' ]]
[[ $(validate_is_test path '/ws/v1') == '/ws/v1' ]]
if [[ -n $(validate_is_test path '/bad space') || -n $(validate_is_test path '/trailing/') ]]; then
    echo '[doctor-scan] invalid path accepted' >&2
    exit 1
fi
echo "[doctor-scan] ok"
