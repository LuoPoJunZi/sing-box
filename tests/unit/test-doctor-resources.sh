#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
. src/core/runtime/doctor.sh
tmp_dir=$(mktemp -d)
trap 'rm -rf -- "$tmp_dir"' EXIT
is_core=sing-box
main_pid=42
systemctl() {
    [[ $* == 'show -p MainPID --value sing-box.service' ]] || return 1
    printf '%s\n' "$main_pid"
}
runtime_doctor_info() { printf 'INFO %s\n' "$*"; }
runtime_doctor_warn() { printf 'WARN %s\n' "$*"; }

# Linux exercises the real procfs layout in addition to synthetic socket data.
if [[ $OSTYPE == linux* && -r /proc/$$/net/tcp ]]; then
    stats=$(runtime_doctor_socket_counts "/proc/$$")
    [[ $stats =~ ^[1-9][0-9]*(\ [0-9]+){5}$ ]]
fi

dir="$tmp_dir/42"
mkdir -p "$dir/net" "$dir/fd"
printf 'VmRSS:\t4096 kB\n' > "$dir/status"
printf 'Max open files            125    250    files\n' > "$dir/limits"
header='  sl  local_address rem_address st tx_queue rx_queue tr tm->when retrnsmt uid timeout inode'
printf '%s\n' "$header" > "$dir/net/tcp"
printf '%s\n' "$header" > "$dir/net/tcp6"
# Mock GNU find on Windows. Do not inspect any real process.
find() {
    [[ $1 == "$dir/fd" ]] || return 1
    awk 'BEGIN { for(i=1;i<=100;i++) printf "fd\nsocket:[%d]\n", i }'
}
row() { printf '0: addr remote %s 0:0 0:0 0 1000 0 %s 1 extra\n' "$1" "$2"; }
row 01 1 >> "$dir/net/tcp"
row 05 2 >> "$dir/net/tcp6"
row 08 3 >> "$dir/net/tcp"
row 0A 4 >> "$dir/net/tcp"
row 02 5 >> "$dir/net/tcp"
row 05 101 >> "$dir/net/tcp"
output=$(runtime_doctor_process_resources "$tmp_dir")
[[ $output == *'RSS: 4096 KiB'* && $output == *'100 / 125'* && $output == *'80%'* ]]
[[ $output == *'ESTABLISHED=1 FIN-WAIT-2=1 CLOSE-WAIT=1 LISTEN=1 其他=1'* && $output != *'#4780'* ]]
printf '%s\n' "$header" > "$dir/net/tcp6"
printf '%s\n' "$header" > "$dir/net/tcp"
for ((i = 1; i <= 100; i++)); do row 05 "$i"; done >> "$dir/net/tcp"
printf 'Max open files  unlimited  unlimited  files\n' > "$dir/limits"
output=$(runtime_doctor_process_resources "$tmp_dir")
[[ $output == *'#4780'* && $output == *'100 / unlimited'* && $output != *'80%'* ]]
find() {
    printf 'fd\n'
    return 1
}
output=$(runtime_doctor_process_resources "$tmp_dir")
[[ $output == *'未核实'* && $output != *'FIN-WAIT-2='* ]]
main_pid=0
output=$(runtime_doctor_process_resources "$tmp_dir")
[[ $output == *'未核实'* && $output != *'RSS:'* ]]
systemctl() {
    if [[ -f $tmp_dir/seen ]]; then
        echo 43
    else
        touch "$tmp_dir/seen"
        echo 42
    fi
}
output=$(runtime_doctor_process_resources "$tmp_dir")
[[ $output == *'主进程变化'* && $output != *'RSS:'* ]]
echo '[doctor-resources] ok'
