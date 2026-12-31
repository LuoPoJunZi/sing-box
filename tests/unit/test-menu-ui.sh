#!/usr/bin/env bash
set -eo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"

fail() {
    echo "[menu-ui] $*" >&2
    exit 1
}

assert_contains() {
    local haystack=$1 needle=$2 label=$3
    grep -Fq -- "$needle" <<< "$haystack" || fail "missing $label: $needle"
}

assert_order() {
    local haystack=$1 first=$2 second=$3 label=$4
    local first_line second_line line_text rest_before_first rest_before_second
    first_line=$(grep -nF -- "$first" <<< "$haystack" | head -n 1 | cut -d: -f1)
    second_line=$(grep -nF -- "$second" <<< "$haystack" | head -n 1 | cut -d: -f1)
    if [[ -z $first_line || -z $second_line ]]; then
        fail "order mismatch for $label: $first ($first_line) before $second ($second_line)"
    fi
    if [[ $first_line -lt $second_line ]]; then
        return 0
    fi
    if [[ $first_line -eq $second_line ]]; then
        line_text=$(sed -n "${first_line}p" <<< "$haystack")
        rest_before_first=${line_text%%"$first"*}
        rest_before_second=${line_text%%"$second"*}
        [[ ${#rest_before_first} -lt ${#rest_before_second} ]] && return 0
    fi
    fail "order mismatch for $label: $first ($first_line) before $second ($second_line)"
}

tmp_dir=$(mktemp -d)
trap 'rm -rf -- "$tmp_dir"' EXIT

export NO_COLOR=1
export TERM=dumb

is_sh_dir="$ROOT_DIR"
is_sh_repo="LuoPoJunZi/sing-box"
is_sh_ver="v26.12.31"
is_core="sing-box"
is_core_name="sing-box"
is_core_ver="1.14.12"
is_core_dir="$tmp_dir/etc/sing-box"
is_conf_dir="$is_core_dir/conf"
is_log_dir="$tmp_dir/log"
is_config_json="$is_core_dir/config.json"
is_sh_bin="/usr/local/bin/sing-box"
is_caddy_dir="$tmp_dir/etc/caddy"
is_caddy_bin="/usr/local/bin/caddy"
mkdir -p "$is_conf_dir" "$is_log_dir"
printf '{}' > "$is_config_json"
printf '{}' > "$is_conf_dir/VLESS-REALITY-443.json"

ui_style() {
    shift
    printf '%b\n' "$*"
}
ui_brand() { ui_style "" "$@"; }
ui_success() { ui_style "" "$@"; }
ui_warn() { ui_style "" "$@"; }
ui_error() { ui_style "" "$@"; }
ui_muted() { ui_style "" "$@"; }
ui_link() { ui_style "" "$@"; }
ui_title() { ui_style "" "$@"; }
ui_key() { ui_style "" "$@"; }
ui_value() { ui_style "" "$@"; }
ui_danger_badge() { ui_style "" "$@"; }
_green() { ui_success "$@"; }
_red() { ui_error "$@"; }
_yellow() { ui_warn "$@"; }
_blue() { ui_value "$@"; }
_cyan() { ui_brand "$@"; }
is_err="[ERR]"
is_warn="[WARN]"

msg() { ui_msg "$@"; }
msg_ul() { ui_msg_ul "$@"; }
err() {
    echo "$is_err $*" >&2
    return 1
}
warn() { echo "$is_warn $*" >&2; }
show_list() { ui_show_list "$@"; }
is_test() { validate_is_test "$@"; }
clear() { :; }
pause() { :; }

list_conf_json_names() {
    find "$is_conf_dir" -maxdepth 1 -type f -name '*.json' -printf '%f\n' | sort
}

. src/core/env/defaults.sh
. src/core/ui/output.sh
. src/core/ui/prompt.sh
. src/core/validate/input.sh
. src/core/domain/store.sh
. src/core/utils/log.sh
. src/core/utils/dns.sh
. src/core/runtime/cron.sh
. src/core/runtime/rollback.sh
. src/core/admin/uninstall.sh
. src/core/admin/menu_actions.sh
. src/core/admin/menu.sh

calls_log="$tmp_dir/calls.log"
: > "$calls_log"
captured_cmd=()
admin_dispatch_command() {
    printf '%s\n' "$*" >> "$calls_log"
    captured_cmd+=("$*")
}
is_main_menu() { echo "CALLED_MAIN_MENU" >> "$calls_log"; }

# 1. Verify Scheme A Main Menu rendering & strict 1..10 order
: > "$calls_log"
main_output=$(admin_is_main_menu <<< $'1\n' 2>&1)
assert_contains "$main_output" "sing-box 管理面板 v26.12.31  |  快捷启动: sb" "main header"
assert_contains "$main_output" "Core: 1.14.12 (running) | Nodes: 1" "main status"
assert_contains "$main_output" "(1)  添加配置" "main option 1"
assert_contains "$main_output" "(5)  服务控制" "main option 5"
assert_contains "$main_output" "(7)  进阶选项" "main option 7"
assert_contains "$main_output" "(8)  完全卸载" "main option 8"
assert_contains "$main_output" "(9)  帮助文档" "main option 9"
assert_contains "$main_output" "(10) 关于脚本" "main option 10"
assert_order "$main_output" "(7)  进阶选项" "(8)  完全卸载" "main 7 before 8"
assert_order "$main_output" "(8)  完全卸载" "(9)  帮助文档" "main 8 before 9"
assert_contains "$(< "$calls_log")" "add" "main choice 1 dispatched add"

# Verify main menu action dispatch 1..4, 6, 8, 9, 10
: > "$calls_log"
for choice in 1 2 3 4 6 8 9 10; do
    admin_menu_run_main_action "$choice" > /dev/null
done
assert_contains "$(< "$calls_log")" "add" "main action 1"
assert_contains "$(< "$calls_log")" "change" "main action 2"
assert_contains "$(< "$calls_log")" "info" "main action 3"
assert_contains "$(< "$calls_log")" "del" "main action 4"
assert_contains "$(< "$calls_log")" "cron" "main action 6"
assert_contains "$(< "$calls_log")" "uninstall" "main action 8"
assert_contains "$(< "$calls_log")" "help" "main action 9"
assert_contains "$(< "$calls_log")" "about" "main action 10"

# 2. Verify set_protocol preserves legacy 1..22 protocol numbering
proto_out=$(ask set_protocol <<< $'18\n' 2>&1)
assert_contains "$proto_out" "sing-box > 添加配置" "protocol header"
assert_contains "$proto_out" "(10) VMess-WS-TLS" "protocol 10 distinct TLS label"
assert_contains "$proto_out" "(18) VLESS-REALITY" "protocol 18"
ask set_protocol <<< $'18\n' > /dev/null
[[ $is_new_protocol == "VLESS-REALITY" ]] || fail "18 did not map to VLESS-REALITY: $is_new_protocol"
for pair in "1:TUIC" "4:VMess-WS" "10:VMess-WS-TLS" "18:VLESS-REALITY" "19:VLESS-HTTP2-REALITY" "20:AnyTLS" "21:CFtunnel" "22:Socks"; do
    num=${pair%%:*}
    expected=${pair#*:}
    ask set_protocol <<< "$num"$'\n' > /dev/null
    [[ $is_new_protocol == "$expected" ]] || fail "protocol $num expected $expected, got $is_new_protocol"
done

# 3. Verify service control panel and returning 0 from advanced submenus back to advanced menu
svc_out=$(admin_menu_run_main_action 5 <<< $'4\n' 2>&1)
assert_contains "$svc_out" "sing-box > 服务控制" "service header"
assert_contains "$svc_out" "(4)  查看详细状态" "service status item"
assert_contains "$(< "$calls_log")" "status" "service 4 dispatch"

# 4. Verify advanced panel 1..14 grouping & hierarchical return on 0 without exiting
: > "$calls_log"
adv_out=$(admin_menu_advanced_panel <<< $'4\n0\n10\n4\n0\n0\n1\n' 2>&1)
assert_contains "$adv_out" "sing-box > 进阶选项" "advanced header"
assert_contains "$adv_out" "sing-box > 进阶选项 > 日志管理" "log submenu header"
assert_contains "$adv_out" "sing-box > 进阶选项 > Reality 伪装域名池" "domain submenu header"
assert_contains "$adv_out" "(0)  返回上级菜单" "child footer label"
assert_contains "$adv_out" "已返回上级菜单..." "child return message"
assert_contains "$(< "$calls_log")" "sub" "advanced fallback selection executed after nested returns"
if grep -Fq "CALLED_MAIN_MENU" "$calls_log"; then
    fail "nested 0 unexpectedly jumped back to main menu"
fi

# Verify direct advanced 1..14 action dispatches
: > "$calls_log"
for choice in 1 2 3 5 6 7 8 11 14; do
    admin_menu_run_advanced_action "$choice" > /dev/null
done
assert_contains "$(< "$calls_log")" "sub" "adv 1"
assert_contains "$(< "$calls_log")" "all" "adv 2"
assert_contains "$(< "$calls_log")" "doctor" "adv 3"
assert_contains "$(< "$calls_log")" "test" "adv 5"
assert_contains "$(< "$calls_log")" "manifest" "adv 6"
assert_contains "$(< "$calls_log")" "backup list" "adv 7"
assert_contains "$(< "$calls_log")" "backup create manual-menu" "adv 8"
assert_contains "$(< "$calls_log")" "bbr" "adv 11"
assert_contains "$(< "$calls_log")" "reinstall" "adv 14"

# Verify log panel, domain panel, update panel, rollback, and DNS panel
admin_menu_run_advanced_action 4 <<< $'2\n' > /dev/null
assert_contains "$(< "$calls_log")" "log del" "log panel action 2"

admin_menu_run_advanced_action 10 <<< $'4\nhttps://WWW.Example.com/\n9\napac\n' > /dev/null
assert_contains "$(< "$calls_log")" "domain add www.example.com 9 apac" "domain panel add"

admin_menu_run_advanced_action 12 <<< $'2\n' > /dev/null
assert_contains "$(< "$calls_log")" "update sh" "update panel action 2"

# Verify interactive DNS custom input cancel returns to DNS menu cleanly
cat << 'EOF' > "$is_config_json"
{"dns":{"servers":[{"tag":"local","type":"local"}]},"route":{"default_domain_resolver":"local"}}
EOF
is_dont_auto_exit=1
manage() { :; }
node_commit_config() { :; }
snapshot_ensure() { :; }
if ! command -v jq > /dev/null 2>&1; then
    jq() { printf '{"dns":{"servers":[]}}\n'; }
fi
dns_out=$(admin_menu_with_parent advanced dns_set <<< $'6\n0\n1\n' 2>&1)
assert_contains "$dns_out" "sing-box > 进阶选项 > 设置 DNS" "dns header"
assert_contains "$dns_out" "Cloudflare DNS (1.1.1.1)" "dns friendly option 1"
assert_contains "$dns_out" "已更新 DNS 为: 1.1.1.1" "dns applied after cancel retry"

# 5. Verify uninstall reminder text references (7) 进阶选项
is_dry_run=1
un_out=$(admin_uninstall 2>&1)
assert_contains "$un_out" "(7) 进阶选项" "uninstall reminder updated to (7)"

echo "[menu-ui] ok"
