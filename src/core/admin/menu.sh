#!/bin/bash

admin_is_main_menu() {
    is_main_start=1
    while :; do
        clear
        ui_hr
        ui_title "     sing-box 管理面板 $is_sh_ver  |  快捷启动: sb"
        ui_hr

        local core_state="" caddy_state="" caddy_show="" node_count=""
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
            caddy_show=" | Caddy: ${caddy_state}"
        fi
        node_count=$(list_conf_json_names '.json$' | wc -l)
        node_count=${node_count//[[:space:]]/}
        echo -e "  Core: ${is_core_ver:-unknown} (${core_state})${caddy_show} | Nodes: ${node_count}"
        ui_divider

        echo -e "  $(ui_section 节点管理)"
        echo -e "    $(ui_option_num 1)  添加配置            $(ui_option_num 2)  更改配置"
        echo -e "    $(ui_option_num 3)  查看节点            $(ui_option_num 4)  删除配置\n"

        echo -e "  $(ui_section 系统与维护)"
        echo -e "    $(ui_option_num 5)  服务控制            $(ui_option_num 6)  自动维护"
        echo -e "    $(ui_option_num 7)  进阶选项            $(ui_option_num 8)  $(ui_danger_text "完全卸载")\n"

        echo -e "  $(ui_section 帮助与关于)"
        echo -e "    $(ui_option_num 9)  帮助文档            $(ui_option_num 10) 关于脚本"
        echo -e "    $(ui_option_num 0)  退出"
        ui_divider

        echo -ne "请输入数字 [$(ui_range 0-10)]: "
        read -r REPLY

        if [[ ! $REPLY ]]; then continue; fi
        if [[ "$REPLY" == "0" ]]; then exit; fi
        if [[ "$REPLY" =~ ^([1-9]|10)$ ]]; then break; fi
        ui_error "输入错误, 请输入 0-10 之间的数字"
        sleep 1
    done

    admin_menu_run_main_action "$REPLY"
}
