#!/usr/bin/env bash
set -euo pipefail
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$ROOT_DIR"
. src/lib/version.sh
. src/core/runtime/doctor/build.sh
tmp_dir=$(mktemp -d)
trap 'rm -rf -- "$tmp_dir"' EXIT

fail() {
    echo "[build-security] $*" >&2
    exit 1
}
runtime_doctor_ok() { printf 'OK:%s\n' "$*"; }
runtime_doctor_warn() { printf 'WARN:%s\n' "$*"; }
runtime_doctor_info() { printf 'INFO:%s\n' "$*"; }

assert_warning() {
    local metadata=$1 expected=$2 output
    if output=$(runtime_doctor_go_build_report fixture "$metadata"); then
        fail "unsafe/unverified metadata passed: $expected"
    fi
    [[ $output == *"$expected"* ]] || fail "warning missing: $expected"
    [[ $output == *'不会自动重编译'* ]] || fail 'mutating recovery implied'
}

# Standard Caddy/go version -m formats, CRLF and paths containing spaces.
safe=$'go\tgo1.26.12\ndep\tgoogle.golang.org/grpc\tv1.83.2\th1:test\ndep\tgithub.com/go-jose/go-jose/v4\tv4.1.6\th1:test\ndep\tgolang.org/x/net\tv0.64.0\th1:test'
output=$(runtime_doctor_go_build_report Caddy "$safe") || fail 'fixed build rejected'
[[ $output != *WARN:* && $output == *'修复基线'* && $output == *'GO-2026-6859'* ]] || fail 'fixed build output incorrect'
output=$(runtime_doctor_go_build_report Caddy "${safe/v0.64.0/v0.60.0}") && fail 'old x/net passed December check'
[[ $output == *'WARN:Caddy x/net (GO-2026-7051/7052)'* && $output == *'x/net/html: v0.60.0 低于 v0.62.0'* ]] || fail 'x/net/html scope note missing'
output=$(runtime_doctor_go_build_report core $'/tmp/path with spaces/core: go1.27.5\r\n\tdep\tgolang.org/x/net\tv0.64.0\th1:test\r\n\tdep\tgoogle.golang.org/grpc\tv1.83.2\r\n\tdep\tgithub.com/go-jose/go-jose/v4\tv4.1.6\r\n') || fail 'Go embedded metadata/CRLF failed'
for version in go1.26.12 go1.27.5 go1.28.0; do
    runtime_doctor_go_build_report fixture "${safe/go1.26.12/$version}" > /dev/null || fail "fixed branch rejected: $version"
done
for version in go1.26.11 go1.27.4; do
    output=$(runtime_doctor_go_build_report fixture "${safe/go1.26.12/$version}") && fail 'old Go passed December check'
    [[ $output == *'OK:fixture GO-2026-6859:'* && $output == *'WARN:fixture Go 2026-12:'* ]] || fail 'Go patch lines conflated'
    for suffix in 97053 97044 97050 97049 97048 97047; do
        [[ $output == *"CVE-2026-$suffix"* ]] || fail "missing CVE-2026-$suffix"
    done
done
assert_warning "${safe/v0.64.0/v0.63.0}" '低于已复核依赖补丁基线 v0.64.0'
assert_warning "${safe/go1.26.12/go1.27.5-rc1}" 'Go 2026-12: 编译版本未核实'
for version in go1.25.5 go1.26.8 go1.27.0 go1.27.1; do
    assert_warning "${safe/go1.26.12/$version}" '受影响版本范围'
done
for version in go1.27rc2 devel go1.26.9-custom unknown; do
    assert_warning "${safe/go1.26.12/$version}" '未核实'
done
for version in go1.26.9 go1.27.2; do
    output=$(runtime_doctor_go_build_report fixture "${safe/go1.26.12/$version}") && fail 'HTTP/2-patched build passed eMudhra check'
    [[ $output == *'eMudhra:'* && $output == *'低于 Go 1.26.10 / 1.27.3'* ]] || fail 'CA-specific warning missing'
    [[ $output == *'GO-2026-6859:'* && $output == *'低于 Go 1.26.11 / 1.27.4'* ]] || fail 'GO-2026-6859 warning missing'
    [[ $output == *'达到已复核 HTTP/2 公告修复基线'* ]] || fail 'HTTP/2 and CA checks were conflated'
done
for version in go1.26.10 go1.27.3; do
    output=$(runtime_doctor_go_build_report fixture "${safe/go1.26.12/$version}") && fail 'pre-1.26.11/1.27.4 build passed GO-2026-6859 check'
    [[ $output == *'OK:fixture eMudhra:'* ]] || fail 'eMudhra-patched build falsely warned on CA'
    [[ $output == *'WARN:fixture GO-2026-6859:'* && $output == *'低于 Go 1.26.11 / 1.27.4'* ]] || fail 'GO-2026-6859 warning missing on 1.26.10/1.27.3'
    [[ $output == *'达到已复核 HTTP/2 公告修复基线'* ]] || fail 'HTTP/2 and GO-2026-6859 checks were conflated'
done
assert_warning "${safe/v0.64.0/v0.59.0}" '低于'
assert_warning "${safe/v0.64.0/v0.60.0-20261001-test}" '未核实'
assert_warning '' '未核实'
assert_warning $'Environment: go1.26.8 linux/amd64\nTags: test' '受影响版本范围'
assert_warning $'Environment: go1.26.9 linux/amd64' 'x/net: 未核实'
assert_warning "$safe"$'\ngo\tgo1.26.8' 'Go 编译版本: 未核实'
assert_warning "$safe"$'\ndep\tgolang.org/x/net\tv0.63.0' 'x/net: 未核实'

# Effective replacement version, not the requested dependency version, wins.
assert_warning "$safe"$'\t\n=>\tgolang.org/x/net\tv0.59.0\th1:test' '低于'
assert_warning "$safe"$'\n=>\t../local-net\t(devel)' '未核实'
assert_warning "$safe"$'\n=>\texample.com/fork/net\tv0.99.0' '未核实'
runtime_doctor_go_build_report fixture "$safe"$'\n=>\tgolang.org/x/net\tv0.65.0\th1:test' > /dev/null || fail 'reviewed replacement rejected'

# Dependencies have their own advisory scopes; upgraded Go/x/net is insufficient.
assert_warning "${safe/v1.83.2/v1.83.1}" 'gRPC: v1.83.1，低于'
assert_warning "${safe/v4.1.6/v4.1.5}" 'go-jose/v4: v4.1.5，低于'
assert_warning "${safe/v1.83.2/v1.84.0-rc1}" 'gRPC: 未核实'
assert_warning "$safe"$'\ndep\tgoogle.golang.org/grpc\tv1.83.2' 'gRPC: 未核实'
assert_warning "$safe"$'\ndep\tgithub.com/go-jose/go-jose/v3\tv3.0.5' 'go-jose/v3: v3.0.5'
for module in google.golang.org/grpc github.com/go-jose/go-jose/v4; do
    key=grpc
    label=gRPC
    version=v1.83.2
    if [[ $module == */v4 ]]; then
        key=jose_v4
        label=go-jose/v4
        version=v4.1.6
    fi
    for replacement in "../local $version" "example.com/fork $version" "$module v0.0.1"; do
        read -r replacement_path replacement_version <<< "$replacement"
        metadata=$(printf '%s\ndep\t%s\t%s\n=>\t%s\t%s\n' "$safe" "$module" "$version" "$replacement_path" "$replacement_version")
        parsed=$(runtime_doctor_parse_go_build <<< "$metadata")
        [[ $parsed == *"$key"$'\tunknown'* ]] || fail "duplicate/replaced dependency trusted: $module"
        assert_warning "$metadata" "$label: 未核实"
    done
    parsed=$(printf 'dep\t%s\t%s\n=>\t%s\tv0.0.1\n' "$module" "$version" "$module" | runtime_doctor_parse_go_build)
    [[ $parsed == *"$key"$'\tv0.0.1'* ]] || fail "effective replacement ignored: $module"
    parsed=$(printf 'dep\t%s\t%s\n=>\t../local\t(devel)\n' "$module" "$version" | runtime_doctor_parse_go_build)
    [[ $parsed == *"$key"$'\tunknown-replacement'* ]] || fail "local replacement ignored: $module"
done

# Read-only native probes. Go/toolchain commands must never be invoked.
native_status=0
native_metadata=$safe
native() {
    case $1 in build-info | version | --version)
        printf '%s\n' "$native_metadata"
        return "$native_status"
        ;;
    *) fail 'unexpected binary invocation' ;; esac
}
forbidden() {
    printf '%s\n' "$*" > "$tmp_dir/unexpected-command"
    return 1
}
go() { forbidden go; }
curl() { forbidden curl; }
wget() { forbidden wget; }
systemctl() { forbidden systemctl; }
install() { forbidden install; }
runtime_doctor_go_build_binary fixture native caddy > /dev/null || fail 'native Caddy fallback failed'
native_status=1
if output=$(runtime_doctor_go_build_binary fixture native caddy); then fail 'failed native output was trusted'; fi
[[ $output == *'未核实'* ]] || fail 'failed native probe not reported'
native_status=0
native_metadata=$'Environment: go1.26.8 linux/amd64'
if runtime_doctor_go_build_binary fixture native core > /dev/null; then fail 'old Go core passed'; fi
native_metadata='cloudflared version 2026.10.1'
if runtime_doctor_go_build_binary fixture native cloudflared > /dev/null; then fail 'cloudflared release tag substituted for build data'; fi

native_metadata=$safe
runtime_doctor_go_build_binary fixture native caddy > /dev/null || fail 'native metadata reader failed'

# The doctor entry point delegates build checks independently of version checks.
is_core_bin="$tmp_dir/core with spaces"
is_caddy_bin="$tmp_dir/caddy"
printf '%s\n' '#!/usr/bin/env bash' > "$is_core_bin"
printf '%s\n' '#!/usr/bin/env bash' > "$is_caddy_bin"
chmod +x "$is_core_bin" "$is_caddy_bin"
runtime_doctor_go_build_binary() {
    printf 'CHECK:%s:%s\n' "$1" "$3"
    return 1
}
if output=$(runtime_doctor_build_security); then fail 'aggregate warnings did not propagate'; fi
[[ $output == *'CHECK:sing-box:core'* && $output == *'CHECK:Caddy:caddy'* ]] || fail 'installed components not checked'
[[ $output == *'不需要在服务器安装 Go'* ]] || fail 'Go installation requirement implied'
grep -q 'if ! runtime_doctor_build_security; then' src/core/runtime/doctor/run.sh || fail 'build checks not wired into sb doctor'
[[ ! -e $tmp_dir/unexpected-command ]] || fail "read-only check ran $(< "$tmp_dir/unexpected-command")"
echo '[build-security] ok: ranges, unknowns, replacements and native probes without Go/toolchain writes'
