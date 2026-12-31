#!/bin/bash

runtime_doctor_sing_box_version() {
    local minimum recommended

    minimum=$(sing_box_minimum_supported_version)
    recommended=$(sing_box_recommended_stable_version)
    if [[ -z ${is_core_ver:-} ]]; then
        runtime_doctor_warn "sing-box 版本: 无法识别，建议检查核心文件"
        return 1
    fi
    if version_is_less_than "$is_core_ver" "$minimum"; then
        runtime_doctor_warn "sing-box 版本: $is_core_ver，建议升级到 $minimum 或更高稳定版"
        runtime_doctor_info "1.13.19 包含读取不可信二进制数据时的内存分配修复."
        return 1
    fi
    if version_is_prerelease "$is_core_ver"; then
        runtime_doctor_warn "sing-box 版本: $is_core_ver 是预发布版，推荐稳定版为 $recommended"
        runtime_doctor_info "默认更新只跟随正式 Release；如无测试需求，建议切回稳定版."
        return 1
    fi
    if version_is_less_than "$is_core_ver" "$recommended"; then
        runtime_doctor_warn "sing-box 版本: $is_core_ver 已达到最低兼容版本 $minimum，但低于推荐稳定版 $recommended"
        runtime_doctor_info "升级前请先处理本次 doctor 列出的 1.14 配置兼容项."
        return 1
    fi
    runtime_doctor_ok "sing-box 版本: $is_core_ver，已达到推荐稳定版基线 $recommended"
}

runtime_doctor_cloudflared_version() {
    local version recommended

    command -v cloudflared > /dev/null 2>&1 || return 0
    version=$(cloudflared --version 2> /dev/null | awk 'NR == 1 {print $3}')
    if [[ -z $version ]]; then
        runtime_doctor_warn "cloudflared 版本: 无法识别"
        return 1
    fi
    if ! cloudflared_version_is_supported "$version"; then
        runtime_doctor_warn "cloudflared 版本: $version 未达到最低安全版 $(cloudflared_minimum_safe_version)，或版本格式未核实"
        runtime_doctor_info "旧版存在 eMudhra 证书信任或 metrics 凭据泄露风险；2026.8.0/2026.8.1 另有路径故障。请在维护窗口验证后执行 sb update cloudflared."
        return 1
    fi
    recommended=$(cloudflared_recommended_stable_version)
    if version_is_less_than "$version" "$recommended"; then
        runtime_doctor_warn "cloudflared 版本: $version，低于已复核稳定基线 $recommended"
        runtime_doctor_info "推荐版包含 Go 1.27.5 / x/net v0.64.0 安全构建及边缘 TLS 1.3 最低要求（基于 2026.10.x-2026.12.0 修复）；请在维护窗口验证后执行 sb update cloudflared，#1736 与 #1815 仍需单独验收."
        return 1
    fi
    runtime_doctor_ok "cloudflared 版本: $version，已达到稳定基线 $recommended；版本检查不代表 #1736/#1815 等已知报告已修复"
}

runtime_doctor_cloudflared_runtime() {
    local unit restarts logs
    local unit_count=0 issue=0

    command -v cloudflared > /dev/null 2>&1 || return 0
    command -v systemctl > /dev/null 2>&1 || return 0

    while IFS= read -r unit; do
        [[ $unit =~ ^cftunnel-[0-9]+\.service$ ]] || continue
        ((unit_count += 1))

        restarts=$(systemctl show "$unit" --property=NRestarts --value 2> /dev/null || true)
        if [[ $restarts =~ ^[0-9]+$ ]] && ((restarts >= 3)); then
            runtime_doctor_warn "cloudflared 隧道: $unit 已自动重启 $restarts 次"
            issue=1
        fi

        command -v journalctl > /dev/null 2>&1 || continue
        logs=$(journalctl --unit "$unit" --since "24 hours ago" --no-pager --lines=200 2> /dev/null || true)
        if grep -Eqi 'QueueProbePacket|segmentation violation|SIGSEGV' <<< "$logs"; then
            runtime_doctor_warn "cloudflared 隧道: $unit 最近日志包含 Docker bridge/QUIC 崩溃特征"
            runtime_doctor_info "请先核对 Docker bridge/QUIC 环境，并在维护窗口隔离验证 --protocol http2；不要仅凭日志自动降级或重启."
            issue=1
        fi
        if grep -Eqi 'CRYPTO_ERROR.*no application protocol|no application protocol.*CRYPTO_ERROR' <<< "$logs"; then
            runtime_doctor_warn "cloudflared 隧道: $unit 最近日志包含 QUIC 握手拒绝且未回退 HTTP/2 的特征"
            runtime_doctor_info "请先确认 UDP/QUIC 网络；需要规避时可在维护窗口显式使用 --protocol http2."
            issue=1
        fi
        if grep -Eqi 'initial tunnel connection failed|Register tunnel error.*context deadline exceeded|context deadline exceeded.*Register tunnel error' <<< "$logs"; then
            runtime_doctor_warn "cloudflared 隧道: $unit 最近日志包含首次连接注册超时退出特征 (#1815)"
            runtime_doctor_info "上游 #1815（首次注册超时被当作永久错误退出）仍处于开放状态；受管服务依赖 systemd Restart=on-failure 拉起，请核查边缘网络波动与重启策略，不自动改写或重启服务."
            issue=1
        fi
        if grep -Eqi 'Incoming request ended abruptly: context canceled|Request failed.*context canceled' <<< "$logs"; then
            runtime_doctor_warn "cloudflared 隧道: $unit 最近日志包含 HTTP/QUIC 请求中途取消特征 (#1852/#1861)"
            runtime_doctor_info "请核查 HTTP、WebSocket、POST 和大响应是否完整。#1854 的数据错位报告不能仅凭日志排除；维护窗口可显式使用 --protocol http2 做对照，不自动修改现有隧道."
            issue=1
        fi
    done < <(systemctl list-unit-files --type=service --no-legend --no-pager 'cftunnel-*.service' 2> /dev/null | awk '{print $1}' | sort -u)

    if [[ $unit_count -gt 0 && $issue -eq 0 ]]; then
        runtime_doctor_ok "cloudflared 隧道: $unit_count 个受管服务未发现频繁重启或已知 QUIC/注册超时错误特征"
    fi
    return "$issue"
}

runtime_doctor_caddy_file_has_forward_auth_risk() {
    local config_file=$1

    [[ -f $config_file ]] || return 1
    grep -Eq '^[[:space:]]*forward_auth([[:space:]]|$)' "$config_file" &&
        grep -Eq '^[[:space:]]*reverse_proxy([[:space:]]|$)' "$config_file"
}

runtime_doctor_caddy_security() {
    local version=${is_caddy_ver:-} recommended config_file detail
    local issue=0
    local config_files=() risk_files=()

    [[ ${is_caddy:-} || -x ${is_caddy_bin:-} ]] || return 0
    if [[ -z $version && -x ${is_caddy_bin:-} ]]; then
        version=$("$is_caddy_bin" version 2> /dev/null | awk 'NR == 1 {print $1}')
    fi
    if [[ -z $version ]]; then
        runtime_doctor_warn "Caddy 版本: 无法识别"
        return 1
    fi

    recommended=$(caddy_recommended_stable_version)
    if version_is_less_than "$version" "$recommended"; then
        runtime_doctor_warn "Caddy 版本: $version，低于已复核稳定基线 $recommended"
        issue=1
    else
        runtime_doctor_ok "Caddy 版本: $version，已达到稳定基线 $recommended"
    fi

    if caddy_version_has_stream_regression "$version"; then
        runtime_doctor_warn "Caddy 长连接: 2.11.6 存在 HTTP/2 崩溃和约 60 秒流中断回归，请在维护窗口升级到 $recommended 或更高稳定版"
        issue=1
    elif version_is_prerelease "$version"; then
        runtime_doctor_warn "Caddy 版本: $version 是预发布版，推荐稳定版为 $recommended"
        issue=1
    fi

    if ! caddy_version_has_forward_auth_risk "$version"; then
        return "$issue"
    fi

    if [[ -n ${is_caddyfile:-} && -f $is_caddyfile ]]; then
        config_files+=("$is_caddyfile")
    fi
    if [[ -n ${is_caddy_conf:-} && -d $is_caddy_conf ]]; then
        while IFS= read -r config_file; do
            config_files+=("$config_file")
        done < <(find "$is_caddy_conf" -maxdepth 1 -type f \( -name '*.conf' -o -name '*.conf.add' \) 2> /dev/null | sort)
    fi
    if [[ -n ${is_caddy_dir:-} && -d $is_caddy_dir/sites ]]; then
        while IFS= read -r config_file; do
            config_files+=("$config_file")
        done < <(find "$is_caddy_dir/sites" -maxdepth 1 -type f -name '*.conf' 2> /dev/null | sort)
    fi

    for config_file in "${config_files[@]}"; do
        if runtime_doctor_caddy_file_has_forward_auth_risk "$config_file"; then
            risk_files+=("$config_file")
        fi
    done
    if [[ ${#risk_files[@]} -eq 0 ]]; then
        runtime_doctor_ok "Caddy forward_auth: 未发现与 reverse_proxy 同文件组合"
        return "$issue"
    fi

    runtime_doctor_warn "Caddy 安全: 当前 $version 有 ${#risk_files[@]} 个配置可能触发 forward_auth/reverse_proxy 上游错连风险"
    for config_file in "${risk_files[@]}"; do
        detail=$(basename "$config_file")
        msg "  - $detail ($config_file)"
    done
    runtime_doctor_info "该问题已在后续正式版修复，建议在维护窗口升级到 $recommended 或更高稳定版；脚本默认配置不使用 forward_auth."
    return 1
}

runtime_doctor_compat_issue_label() {
    case $1 in
        reality_client_auth) printf '%s\n' "Reality 与 TLS 客户端认证冲突（1.14.9 起拒绝，请手动核实认证需求）" ;;
        removed_ccm_ocm_service) printf '%s\n' "已移除的 ccm/ocm 服务（1.14.10 起移除，请手动移除或迁移）" ;;
        legacy_dns_server) printf '%s\n' "旧 DNS server" ;;
        legacy_dns_special_server) printf '%s\n' "特殊旧 DNS server" ;;
        legacy_dns_server_options) printf '%s\n' "旧 DNS server 策略字段" ;;
        legacy_dns_fakeip) printf '%s\n' "旧 FakeIP" ;;
        legacy_dns_outbound_rule) printf '%s\n' "旧 DNS outbound 规则" ;;
        dns_independent_cache) printf '%s\n' "independent_cache" ;;
        cache_store_rdrc) printf '%s\n' "store_rdrc" ;;
        dns_legacy_address_filter) printf '%s\n' "旧 DNS 地址过滤" ;;
        dns_legacy_strategy) printf '%s\n' "旧 DNS strategy" ;;
        dns_rule_set_accept_empty) printf '%s\n' "rule_set_ip_cidr_accept_empty" ;;
        legacy_rule_set_download_detour) printf '%s\n' "远程规则集 download_detour" ;;
        implicit_rule_set_http_client) printf '%s\n' "远程规则集隐式 HTTP 客户端" ;;
        inline_acme) printf '%s\n' "内联 TLS ACME" ;;
        *) printf '%s\n' "$1" ;;
    esac
}

runtime_doctor_sing_box_config_compat() {
    local config_file config_name issue_key issue_count label detail="" report
    local issue_total=0 issue_config_count=0
    local config_files=() node_configs=() issue_items=() manual_files=()

    command -v jq > /dev/null 2>&1 || return 0
    [[ -f $is_config_json ]] && config_files+=("$is_config_json")
    if [[ -d $is_conf_dir ]]; then
        mapfile -t node_configs < <(find "$is_conf_dir" -maxdepth 1 -type f -name '*.json' 2> /dev/null | sort)
        config_files+=("${node_configs[@]}")
    fi

    for config_file in "${config_files[@]}"; do
        if ! report=$(compat_sing_box_issue_report "$config_file"); then
            issue_items+=("${config_file##*/}: 配置解析失败，请检查 JSON 格式与文件权限")
            ((issue_total += 1))
            ((issue_config_count += 1))
            continue
        fi
        detail=""
        while IFS=$'\t' read -r issue_key issue_count; do
            issue_count=${issue_count%$'\r'}
            [[ $issue_key && $issue_count =~ ^[0-9]+$ ]] || continue
            label=$(runtime_doctor_compat_issue_label "$issue_key")
            detail="${detail:+$detail, }$label=$issue_count"
            ((issue_total += issue_count))
        done <<< "$report"
        if [[ $detail ]]; then
            config_name=$(basename "$config_file")
            issue_items+=("$config_name: $detail")
            ((issue_config_count += 1))
        fi
    done

    if [[ $issue_total -eq 0 ]]; then
        runtime_doctor_ok "sing-box 配置兼容: 未发现已知旧格式或弃用字段"
        return 0
    fi

    runtime_doctor_warn "sing-box 配置兼容: $issue_config_count 个文件包含 $issue_total 项待迁移配置"
    for detail in "${issue_items[@]}"; do
        msg "  - $detail"
    done
    mapfile -t manual_files < <(compat_sing_box_114_manual_files "$is_config_json" "$is_conf_dir")
    if [[ ${#manual_files[@]} -gt 0 ]]; then
        runtime_doctor_info "以下配置在升级 sing-box 1.14 前需要手动迁移:"
        for config_file in "${manual_files[@]}"; do
            msg "  - $config_file"
        done
    else
        runtime_doctor_info "普通旧 DNS address 可由 sb update core 在候选核心校验通过后自动迁移."
    fi
    runtime_doctor_info "其余弃用字段建议按提示逐步清理，为 sing-box 1.16 做准备."
    return 1
}
