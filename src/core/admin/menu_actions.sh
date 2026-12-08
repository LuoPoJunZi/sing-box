#!/bin/bash

admin_menu_run() {
    admin_dispatch_command "$@"
}

admin_menu_with_parent() {
    local prev_parent=${is_parent_menu:-}
    local target_parent=$1
    local rc=0
    shift

    is_parent_menu=$target_parent
    if "$@"; then
        rc=0
    else
        rc=$?
    fi
    is_parent_menu=$prev_parent
    return "$rc"
}

admin_menu_run_service_action() {
    case $1 in
        1)
            admin_menu_run start
            msg "\n管理状态执行: $(_green "$is_do_manage")\n"
            ;;
        2)
            admin_menu_run stop
            msg "\n管理状态执行: $(_green "$is_do_manage")\n"
            ;;
        3)
            admin_menu_run restart
            msg "\n管理状态执行: $(_green "$is_do_manage")\n"
            ;;
        4) admin_menu_run status ;;
    esac
}

admin_menu_service_panel() {
    local core_state="" caddy_state="" caddy_show=""
    if [[ -n ${is_core_stop:-} ]]; then
        core_state="$(_red "stopped")"
    else
        core_state="$(_green "running")"
    fi
    if [[ -n ${is_caddy:-} ]]; then
        if [[ -n ${is_caddy_stop:-} ]]; then
            caddy_state="$(_red "stopped")"
        else
            caddy_state="$(_green "running")"
        fi
        caddy_show=" | Caddy ${caddy_state}"
    fi
    is_opt_sub_header="当前状态: Core ${core_state}${caddy_show}"
    is_tmp_list=("启动服务" "停止服务" "重启服务" "查看详细状态")
    ask list is_do_manage "" "sing-box > 服务控制" || return 0
    admin_menu_run_service_action "$REPLY"
}

admin_menu_run_update_action() {
    local index=$1 target=""

    if [[ $index =~ ^[0-9]+$ && $index -ge 1 && $index -le ${#admin_menu_update_targets[@]} ]]; then
        target=${admin_menu_update_targets[$((index - 1))]}
        admin_menu_run update "$target"
    fi
}

admin_menu_update_panel() {
    is_tmp_list=("更新 $is_core_name 核心" "更新管理脚本")
    admin_menu_update_targets=(core sh)
    if [[ $is_caddy ]]; then
        is_tmp_list+=("更新 Caddy")
        admin_menu_update_targets+=(caddy)
    fi
    if command -v cloudflared > /dev/null 2>&1; then
        is_tmp_list+=("更新 cloudflared")
        admin_menu_update_targets+=(cloudflared)
    fi
    admin_menu_with_parent advanced ask list is_do_update "" "sing-box > 进阶选项 > 手动更新" || return 0
    admin_menu_run_update_action "$REPLY"
}

admin_menu_log_panel() {
    is_tmp_list=(
        "查看实时日志 (按 Ctrl+C 退出)"
        "清空当前日志文件"
        "设置日志级别: info (默认)"
        "设置日志级别: warn (仅警告与错误)"
        "关闭日志记录 (none)"
    )
    admin_menu_with_parent advanced ask list is_do_log "" "sing-box > 进阶选项 > 日志管理" || return 0
    case $REPLY in
        1) admin_menu_run log ;;
        2) admin_menu_run log del ;;
        3) admin_menu_run log info ;;
        4) admin_menu_run log warn ;;
        5) admin_menu_run log none ;;
    esac
}

admin_menu_domain_panel() {
    local domain_input="" weight_input="" region_input=""

    while :; do
        is_ask_back=
        is_tmp_list=(
            "查看当前域名池 (内置 + 自定义)"
            "测试域名连通性"
            "自动优选最佳 SNI 域名"
            "添加自定义伪装域名"
            "移除或禁用伪装域名"
        )
        admin_menu_with_parent advanced ask list is_do_domain "" "sing-box > 进阶选项 > Reality 伪装域名池" || return 0
        case $REPLY in
            1) admin_menu_run domain list ;;
            2) admin_menu_run domain test ;;
            3) admin_menu_run domain pick ;;
            4)
                domain_input=
                if ! admin_menu_with_parent domain ask string domain_input "请输入要添加的伪装域名 (例如 www.example.com)"; then
                    continue
                fi
                if declare -F domain_normalize > /dev/null 2>&1; then
                    domain_input=$(domain_normalize "$domain_input")
                fi
                if [[ ! $(is_test domain "$domain_input") ]]; then
                    warn "域名格式无效: $domain_input"
                    continue
                fi
                weight_input=
                is_default_arg=5
                if ! admin_menu_with_parent domain ask string weight_input "请输入权重 1-20 (默认 5)"; then
                    continue
                fi
                if [[ ! $weight_input =~ ^[0-9]+$ || $weight_input -lt 1 || $weight_input -gt 20 ]]; then
                    warn "权重需为 1-20 的数字: $weight_input"
                    continue
                fi
                region_input=
                is_default_arg=global
                if ! admin_menu_with_parent domain ask string region_input "请输入区域 [global|us|eu|apac] (默认 global)"; then
                    continue
                fi
                admin_menu_run domain add "$domain_input" "$weight_input" "$region_input"
                ;;
            5)
                domain_input=
                if ! admin_menu_with_parent domain ask string domain_input "请输入要移除或禁用的伪装域名"; then
                    continue
                fi
                if declare -F domain_normalize > /dev/null 2>&1; then
                    domain_input=$(domain_normalize "$domain_input")
                fi
                if [[ ! $(is_test domain "$domain_input") ]]; then
                    warn "域名格式无效: $domain_input"
                    continue
                fi
                admin_menu_run domain del "$domain_input"
                ;;
        esac
        return 0
    done
}

admin_menu_ask_advanced_action() {
    ui_submenu_header "sing-box > 进阶选项"

    echo -e "  $(ui_section 节点导出)"
    echo -e "    $(ui_option_num 1)  节点订阅            $(ui_option_num 2)  全部节点\n"

    echo -e "  $(ui_section 诊断与日志)"
    echo -e "    $(ui_option_num 3)  系统诊断            $(ui_option_num 4)  日志管理"
    echo -e "    $(ui_option_num 5)  测试运行            $(ui_option_num 6)  安装清单\n"

    echo -e "  $(ui_section 快照与回滚)"
    echo -e "    $(ui_option_num 7)  快照列表            $(ui_option_num 8)  创建快照"
    echo -e "    $(ui_option_num 9)  回滚快照\n"

    echo -e "  $(ui_section 网络与维护)"
    echo -e "    $(ui_option_num 10) 伪装域名            $(ui_option_num 11) 启用 BBR"
    echo -e "    $(ui_option_num 12) 手动更新            $(ui_option_num 13) 设置 DNS"
    echo -e "    $(ui_option_num 14) $(ui_danger_text "重装脚本")            $(ui_option_num 0)  返回面板"
    ui_divider

    while :; do
        echo -ne "请输入数字 [$(ui_range 0-14)]: "
        read -r REPLY
        if [[ "$REPLY" == "0" ]]; then
            echo
            ui_cancel_msg
            sleep 0.5
            is_main_menu
            exit 0
        fi
        if [[ "$REPLY" =~ ^([1-9]|1[0-4])$ ]]; then
            break
        fi
        msg "输入${is_err}"
    done
}

admin_menu_run_advanced_action() {
    case $1 in
        1) admin_menu_run sub ;;
        2) admin_menu_run all ;;
        3) admin_menu_run doctor ;;
        4) admin_menu_log_panel ;;
        5) admin_menu_run test ;;
        6) admin_menu_run manifest ;;
        7) admin_menu_run backup list ;;
        8) admin_menu_run backup create manual-menu ;;
        9) admin_menu_with_parent advanced admin_menu_run rollback ;;
        10) admin_menu_domain_panel ;;
        11) admin_menu_run bbr ;;
        12) admin_menu_update_panel ;;
        13) admin_menu_with_parent advanced admin_menu_run dns ;;
        14) admin_menu_run reinstall ;;
    esac
}

admin_menu_advanced_panel() {
    while :; do
        is_ask_back=
        admin_menu_ask_advanced_action
        admin_menu_run_advanced_action "$REPLY"
        [[ ${is_ask_back:-} == 1 ]] || break
    done
}

admin_menu_run_main_action() {
    case $1 in
        1) admin_menu_run add ;;
        2) admin_menu_run change ;;
        3) admin_menu_run info ;;
        4) admin_menu_run del ;;
        5) admin_menu_service_panel ;;
        6) admin_menu_run cron ;;
        7) admin_menu_advanced_panel ;;
        8) admin_menu_run uninstall ;;
        9)
            msg
            admin_menu_run help
            ;;
        10) admin_menu_run about ;;
    esac
}
