#!/bin/bash

# /proc/PID/net is namespace-wide. Only count inodes held by the main PID.
# A single find avoids spawning a readlink process for every descriptor.
runtime_doctor_socket_counts() (
    set -o pipefail
    local dir=$1 tables=("$1/net/tcp")
    if [[ -e $dir/net/tcp6 ]]; then tables+=("$dir/net/tcp6"); fi
    find "$dir/fd" -mindepth 1 -maxdepth 1 -type l -printf 'fd\n' -lname 'socket:*' -printf '%l\n' |
        awk '
            FILENAME == "-" {
                if ($0 == "fd") fd++
                else if ($0 ~ /^socket:\[[0-9]+\]$/) sockets[substr($0, 9, length($0)-9)] = 1
                next
            }
            FNR == 1 { if ($1 == "sl" && $4 == "st" && /[[:space:]]inode/) headers++; next }
            $10 in sockets { count[$4]++; total++ }
            END {
                if (!fd || headers != ARGC-2) exit 1
                printf "%d %d %d %d %d %d\n", fd, count["01"], count["05"], count["08"], count["0A"],
                    total-count["01"]-count["05"]-count["08"]-count["0A"]
            }
        ' - "${tables[@]}"
)

runtime_doctor_process_resources() {
    local root=${1:-/proc} pid dir rss limit counts fd established fin close listen other
    pid=$(systemctl show -p MainPID --value "$is_core.service" 2> /dev/null) || pid=""
    if [[ ! $pid =~ ^[1-9][0-9]*$ ]]; then
        runtime_doctor_info "sing-box 进程资源: 未核实，无法获取服务主进程 PID"
        return 0
    fi
    dir="$root/$pid"
    rss=$(awk '$1=="VmRSS:" && $2 ~ /^[0-9]+$/ && $3=="kB" {print $2; exit}' "$dir/status" 2> /dev/null) || rss=""
    limit=$(awk '/^Max open files / && $4 ~ /^([0-9]+|unlimited)$/ {print $4; exit}' "$dir/limits" 2> /dev/null) || limit=""
    counts=$(runtime_doctor_socket_counts "$dir" 2> /dev/null) || counts=""
    if [[ $(systemctl show -p MainPID --value "$is_core.service" 2> /dev/null) != "$pid" ]]; then
        runtime_doctor_info "sing-box 进程资源: 采样期间主进程变化，结果未核实"
        return 0
    fi
    if [[ $rss ]]; then rss="$rss KiB"; fi
    runtime_doctor_info "sing-box PID $pid 常驻内存 RSS: ${rss:-未核实}"
    if [[ ! $counts ]]; then
        runtime_doctor_info "sing-box 文件描述符及 TCP 状态未核实，请检查 procfs 权限和进程状态"
        return 0
    fi
    read -r fd established fin close listen other <<< "$counts"
    runtime_doctor_info "文件描述符: $fd / ${limit:-未核实}（软上限）"
    runtime_doctor_info "进程 TCP: ESTABLISHED=$established FIN-WAIT-2=$fin CLOSE-WAIT=$close LISTEN=$listen 其他=$other"
    if [[ $limit =~ ^[1-9][0-9]{0,14}$ ]] && ((fd * 100 >= limit * 80)); then
        runtime_doctor_warn "文件描述符使用率达到 80%，请复查连接数量及资源趋势"
    fi
    if ((fin + close >= 100 && fin + close >= established)); then
        runtime_doctor_warn "TCP 半关闭连接较多，请分时复查连接数、RSS 和文件描述符趋势；单次采样不能确认泄漏（上游 #4780）"
    fi
    return 0
}
