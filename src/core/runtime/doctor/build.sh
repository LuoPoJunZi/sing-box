#!/bin/bash

# Read local Go metadata only. No downloads, probing, configuration writes or
# service changes. Module replacements must not hide older/forked dependencies.
runtime_doctor_parse_go_build() {
    awk '
        BEGIN {
            paths["x_net"]="golang.org/x/net"
            paths["grpc"]="google.golang.org/grpc"
            paths["jose_v3"]="github.com/go-jose/go-jose/v3"
            paths["jose_v4"]="github.com/go-jose/go-jose/v4"
            for (key in paths) keys[paths[key]]=key
        }
        function remember_go(value) {
            if (go_version != "" && go_version != value) go_version="unknown"
            else go_version=value
        }
        { sub(/\r$/, "") }
        $1 == "=>" && pending != "" {
            versions[pending]=($2 == paths[pending] ? $3 : "unknown-replacement")
            pending=""
            next
        }
        { pending="" }
        $1 == "go" { remember_go($2) }
        $1 == "Environment:" {
            for (i=2; i<=NF; i++) if ($i ~ /^go[0-9]/) remember_go($i)
        }
        $0 ~ /:[[:space:]]+go[0-9][^[:space:]]*$/ { remember_go($NF) }
        $1 == "dep" && $2 in keys {
            key=keys[$2]
            if (seen[key]++) conflicts[key]=1
            else versions[key]=$3
            pending=key
        }
        END {
            print "go\t" (go_version == "" ? "unknown" : go_version)
            for (key in paths) print key "\t" (versions[key] == "" || conflicts[key] ? "unknown" : versions[key])
        }
    '
}

runtime_doctor_go_build_report() {
    local label=$1 metadata=$2 field value go_version=unknown net_version=unknown
    local grpc_version=unknown jose_v3=unknown jose_v4=unknown
    local issue=0

    while IFS=$'\t' read -r field value; do
        case $field in
            go) go_version=$value ;;
            x_net) net_version=$value ;;
            grpc) grpc_version=$value ;;
            jose_v3) jose_v3=$value ;;
            jose_v4) jose_v4=$value ;;
        esac
    done < <(runtime_doctor_parse_go_build <<< "$metadata")

    runtime_doctor_go_ca_report "$label" "$go_version" || issue=1
    runtime_doctor_go_http1_report "$label" "$go_version" || issue=1
    runtime_doctor_go_december_report "$label" "$go_version" || issue=1
    runtime_doctor_module_report "$label" 'x/net (GO-2026-7051/7052)' "$net_version" 0.64.0 \
        '核查 IDNA 与 HTTP/2 trailers；Go 1.27+ 的外部 http2 相关方法仅在 http2legacy 构建中使用' || issue=1
    runtime_doctor_module_report "$label" gRPC "$grpc_version" 1.83.2 \
        'HTTP/2 帧处理及路径授权/xDS 公告；需核对是否编入并使用相应传输/授权路径' || issue=1
    runtime_doctor_module_report "$label" go-jose/v4 "$jose_v4" 4.1.6 \
        'JWE/JWK 公告；需核对是否解析不可信令牌或 RSA JWK' || issue=1
    if [[ $jose_v3 != unknown ]]; then
        runtime_doctor_warn "$label go-jose/v3: $jose_v3；此维护分支无已复核的 JWK 修复版本，需核对实际调用并跟踪迁移"
        issue=1
    else
        runtime_doctor_info "$label go-jose/v3: 未核实；该输出未列出不等于已确认未编入，不根据 v4 版本推断 v3 安全"
    fi

    # Scope: GO-2026-6603 / GO-2026-6617 only, not a vulnerability scanner.
    if [[ $go_version =~ ^go[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        value=${go_version#go}
        if { version_is_at_least "$value" 1.26.9 && version_is_less_than "$value" 1.27.0; } || version_is_at_least "$value" 1.27.2; then
            runtime_doctor_ok "$label Go 编译版本: $go_version，达到已复核 HTTP/2 公告修复基线"
        else
            runtime_doctor_warn "$label Go 编译版本: $go_version，落在 GO-2026-6603/GO-2026-6617 受影响版本范围"
            issue=1
        fi
    else
        runtime_doctor_warn "$label Go 编译版本: 未核实 ($go_version)，不能据组件版本认定安全"
        issue=1
    fi

    if [[ $net_version =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        if version_is_at_least "$net_version" 0.60.0; then
            runtime_doctor_ok "$label x/net: $net_version，达到已复核 HTTP/2 公告修复基线"
            if version_is_less_than "$net_version" 0.62.0; then
                runtime_doctor_info "$label x/net/html: $net_version 低于 v0.62.0（CVE-2026-78661/CVE-2026-97045 仅影响解析不可信 HTML 的场景）"
            fi
        else
            runtime_doctor_warn "$label x/net: $net_version，低于 GO-2026-6603/GO-2026-6617 修复版本 v0.60.0"
            issue=1
        fi
    else
        runtime_doctor_warn "$label x/net: 未核实 ($net_version)，缺失或自定义替换不等于不受影响"
        issue=1
    fi
    if [[ $issue -eq 1 ]]; then
        runtime_doctor_info "请结合实际调用路径核查，优先采用上游安全构建。12 月补丁基线为 Go 1.26.12 或 1.27.5+，x/net 至少 v0.64.0."
        runtime_doctor_info "这不是可利用性结论；不会自动重编译、替换二进制、停用协议或重启服务."
    fi
    return "$issue"
}

# https://groups.google.com/g/golang-announce/c/m-SiZ8ZdQyI
runtime_doctor_go_december_report() {
    local label=$1 go_version=$2 version=${2#go}
    if [[ ! $go_version =~ ^go[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        runtime_doctor_warn "$label Go 2026-12: 编译版本未核实，无法确认 6 项标准库补丁"
    elif { version_is_at_least "$version" 1.26.12 && version_is_less_than "$version" 1.27.0; } || version_is_at_least "$version" 1.27.5; then
        runtime_doctor_ok "$label Go 2026-12: $go_version 达到 6 项标准库补丁基线"
        return 0
    else
        runtime_doctor_warn "$label Go 2026-12: $go_version 低于 Go 1.26.12 / 1.27.5 补丁基线"
    fi
    runtime_doctor_info "核查 HTTPS 代理连接复用（CVE-2026-97053）、IDNA（CVE-2026-97044）、JSON 解码（CVE-2026-97050）."
    runtime_doctor_info "核查 multipart（CVE-2026-97049）、媒体类型解析（CVE-2026-97048）及反向代理 trailers（CVE-2026-97047）."
    return 1
}

# This compares reviewed advisory baselines, not configuration reachability.
# Native output may omit modules entirely; absence is never a security pass.
runtime_doctor_module_report() {
    local label=$1 module=$2 version=$3 minimum=$4 scope=$5

    if [[ $version =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        if version_is_at_least "$version" "$minimum"; then
            runtime_doctor_ok "$label $module: $version，达到已复核依赖补丁基线 v$minimum（非完整安全验收）"
            return 0
        fi
        runtime_doctor_warn "$label $module: $version，低于已复核依赖补丁基线 v$minimum；$scope"
    else
        runtime_doctor_warn "$label $module: 未核实 ($version)，缺失/预发布/本地或分叉替换不等于安全；$scope"
    fi
    runtime_doctor_info "应在隔离开发环境核对官方二进制副本及公告适用条件；不会自动重编译、替换或重启服务."
    return 1
}

# Separate from HTTP/2 and eMudhra: GO-2026-6859 (CVE-2026-97054) affects HTTP/1
# servers concurrently writing response headers under MaxBytesReader/MaxBytesHandler.
runtime_doctor_go_http1_report() {
    local label=$1 go_version=$2 version

    if [[ $go_version =~ ^go[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        version=${go_version#go}
        if { version_is_at_least "$version" 1.26.11 && version_is_less_than "$version" 1.27.0; } || version_is_at_least "$version" 1.27.4; then
            runtime_doctor_ok "$label GO-2026-6859: $go_version 达到 net/http MaxBytesReader 补丁基线"
            return 0
        fi
        runtime_doctor_warn "$label GO-2026-6859: $go_version 低于 Go 1.26.11 / 1.27.4 补丁基线（影响启用请求体大小限制的 HTTP/1 服务）"
    else
        runtime_doctor_warn "$label GO-2026-6859: Go 编译版本未核实，不能排除 HTTP/1 MaxBytesReader 竞态风险"
    fi
    runtime_doctor_info "请结合实际 HTTP/1 请求体限制配置核查上游安全构建；不会自动重编译、替换或重启服务."
    return 1
}

# Separate from the HTTP/2 checks: a patched HTTP/2 build can still trust the
# compromised eMudhra intermediates. Native metadata is not a TLS path test.
runtime_doctor_go_ca_report() {
    local label=$1 go_version=$2 version

    if [[ $go_version =~ ^go[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
        version=${go_version#go}
        if { version_is_at_least "$version" 1.26.10 && version_is_less_than "$version" 1.27.0; } || version_is_at_least "$version" 1.27.3; then
            runtime_doctor_ok "$label eMudhra: $go_version 达到 Go 中间证书拒信任补丁基线（非实际 TLS 路径验收）"
            return 0
        fi
        runtime_doctor_warn "$label eMudhra: $go_version 低于 Go 1.26.10 / 1.27.3 补丁基线，需核查证书信任风险"
    else
        runtime_doctor_warn "$label eMudhra: Go 编译版本未核实，不能认定已阻止受损中间证书"
    fi
    runtime_doctor_info "请验证上游安全构建及实际 TLS 校验路径；不会自动重编译、替换或重启服务."
    return 1
}

runtime_doctor_go_build_binary() {
    local label=$1 binary=$2 kind=$3 metadata=""

    case $kind in
        caddy) metadata=$("$binary" build-info 2> /dev/null) || metadata="" ;;
        core) metadata=$("$binary" version 2> /dev/null) || metadata="" ;;
        cloudflared) metadata=$("$binary" --version 2> /dev/null) || metadata="" ;;
        *) return 1 ;;
    esac
    # Do not invoke Go automatically: even "go version -m" can initialize Go
    # telemetry/cache state. Missing native metadata must remain unverified.
    runtime_doctor_go_build_report "$label" "$metadata"
}

runtime_doctor_build_security() {
    local issue=0 binary=""

    if [[ -x ${is_core_bin:-} ]]; then
        runtime_doctor_go_build_binary sing-box "$is_core_bin" core || issue=1
    fi
    if [[ -x ${is_caddy_bin:-} ]]; then
        runtime_doctor_go_build_binary Caddy "$is_caddy_bin" caddy || issue=1
    fi
    if binary=$(command -v cloudflared) && [[ -x $binary ]]; then
        runtime_doctor_go_build_binary cloudflared "$binary" cloudflared || issue=1
    fi
    runtime_doctor_info "编译依赖检查覆盖 12 月 Go/x/net、HTTP/2、GO-2026-6859、eMudhra 及 gRPC/JOSE 公告基线；缺失信息保持未核实。可在隔离开发机用 go version -m <二进制副本> 补查，不需要在服务器安装 Go，doctor 也不自动调用 Go."
    runtime_doctor_info "系统 CA/自定义 CA/内置证书库状态未核实：请按发行版公告更新并单独验证实际 TLS 路径。浏览器或 curl 测试通过不代表其他应用安全；doctor 不联网探测或修改信任库."
    return "$issue"
}
