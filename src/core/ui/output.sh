#!/bin/bash

ui_msg() { echo -e "$@"; }

ui_msg_ul() { ui_link "$@"; }

ui_hr() {
    case ${1:-56} in
        64) ui_brand "================================================================" ;;
        *) ui_brand "========================================================" ;;
    esac
}

ui_divider() {
    case ${1:-56} in
        64) ui_muted "----------------------------------------------------------------" ;;
        *) ui_muted "--------------------------------------------------------" ;;
    esac
}

ui_section() { ui_warn "$@"; }

ui_option_num() { ui_key "($1)"; }

ui_range() { ui_error "$@"; }

ui_submenu_header() {
    local title=$1 width=${2:-56}
    msg
    ui_hr "$width"
    ui_title "  $title"
    ui_hr "$width"
}

ui_submenu_footer() {
    local return_label=${1:-返回主面板} width=${2:-56}
    ui_divider "$width"
    echo -e "  $(ui_option_num 0)  $return_label"
    ui_divider "$width"
}

ui_back_msg() { ui_warn "已返回上级菜单..."; }

ui_cancel_msg() { ui_warn "已安全取消当前操作，正在返回主面板..."; }

ui_success_msg() { msg "$(ui_success "[OK]") $*"; }

ui_warn_msg() { msg "$(ui_warn "[WARN]") $*"; }

ui_error_msg() { msg "$(ui_error "[ERR]") $*"; }

ui_danger_text() { ui_error "$@"; }

ui_pause() {
    echo
    echo -ne "按 $(_green Enter 回车键) 继续, 或按 $(_red Ctrl + C) 取消."
    read -rs -d $'\n'
    echo
}

ui_show_list() {
    local index=1 item
    for item in "$@"; do
        if [[ $index -lt 10 ]]; then
            echo -e "  $(ui_option_num "$index")  $item"
        else
            echo -e "  $(ui_option_num "$index") $item"
        fi
        ((index++))
    done
}

ui_footer_msg() {
    if [[ $is_core_stop && ! $is_new_json ]]; then ui_warn_msg "$is_core_name 当前处于停止状态."; fi
    if [[ $is_caddy_stop && $host ]]; then ui_warn_msg "Caddy 当前处于停止状态."; fi
    msg "------------- END -------------"
    msg "项目(Github): $(msg_ul https://github.com/${is_sh_repo})"
    msg
}
