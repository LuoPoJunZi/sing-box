#!/bin/bash

validate_is_test() {
    local value=${2:-}

    case $1 in
        number)
            printf '%s\n' "$value" | grep -E '^[1-9][0-9]*$'
            ;;
        port)
            if [[ $(validate_is_test number "$value") ]]; then
                if [[ $value -le 65535 ]]; then
                    echo ok
                fi
            fi
            ;;
        port_used)
            if [[ $(validate_is_port_used "$value") && ! $is_cant_test_port ]]; then
                echo ok
            fi
            ;;
        domain)
            printf '%s\n' "$value" | grep -E -i '^\w(\w|-|\.)*\.\w+$'
            ;;
        path)
            printf '%s\n' "$value" | grep -E -i '^/[A-Za-z0-9_]([A-Za-z0-9_/-]*[A-Za-z0-9_])?$'
            ;;
        uuid)
            printf '%s\n' "$value" | grep -E -i '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
            ;;
    esac
}

validate_is_port_used() {
    if command -v netstat > /dev/null 2>&1; then
        if [[ ! $is_used_port ]]; then
            is_used_port="$(netstat -tunlp 2> /dev/null | sed -n 's/.*:\([0-9]\+\).*/\1/p' | sort -nu)"
        fi
        printf '%s\n' "$is_used_port" | sed 's/ /\n/g' | grep -Fx -- "${1:-}"
        return
    fi
    if command -v ss > /dev/null 2>&1; then
        if [[ ! $is_used_port ]]; then
            is_used_port="$(ss -tunlp 2> /dev/null | sed -n 's/.*:\([0-9]\+\).*/\1/p' | sort -nu)"
        fi
        printf '%s\n' "$is_used_port" | sed 's/ /\n/g' | grep -Fx -- "${1:-}"
        return
    fi
    is_cant_test_port=1
    msg "$is_warn 无法检测端口是否可用."
    msg "请执行: $(_yellow "${cmd} update -y; ${cmd} install net-tools -y") 来修复此问题."
}
