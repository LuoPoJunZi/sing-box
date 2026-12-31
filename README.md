<div align="center">
  <h1>sing-box</h1>
  <p>面向 Linux 服务器的一键安装与节点管理脚本</p>
  <p><strong>安装即用 · 菜单清晰 · 更新可靠 · 回滚安全</strong></p>

  <p>
    <a href="https://www.gnu.org/software/bash/"><img alt="Language: Bash" src="https://img.shields.io/badge/Language-Bash-4EAA25?style=flat-square&amp;logo=gnubash&amp;logoColor=white"></a>
    <img alt="Platform: Linux" src="https://img.shields.io/badge/Platform-Linux-FCC624?style=flat-square&amp;logo=linux&amp;logoColor=black">
    <a href="https://github.com/LuoPoJunZi/sing-box/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/LuoPoJunZi/sing-box?style=flat-square&amp;label=Version&amp;color=0A7FBC"></a>
    <a href="./LICENSE"><img alt="License: GPL-3.0" src="https://img.shields.io/github/license/LuoPoJunZi/sing-box?style=flat-square&amp;label=License&amp;color=007EC6"></a>
  </p>

  <p>
    <a href="./README.md"><img alt="简体中文" src="https://img.shields.io/badge/-%E7%AE%80%E4%BD%93%E4%B8%AD%E6%96%87-244B5A?style=for-the-badge"></a>
    <a href="./README.en.md"><img alt="English" src="https://img.shields.io/badge/-ENGLISH-244B5A?style=for-the-badge"></a>
  </p>
</div>

---

## 1. 功能概览

- 支持 20+ 协议与组合
- 菜单 + 命令行双入口
- 订阅聚合导出（Base64 / 临时 Web）
- Reality 域名池管理（健康检查、权重、区域）
- Cloudflare Tunnel 场景支持（无公网 IP 可用）

---

## 2. 运行环境

### 2.1 服务器环境（运行脚本）

- Ubuntu 20.04+
- Debian 11+
- CentOS 7+
- 架构：`x86_64` / `arm64`
- 必须使用 `root`
- 依赖：`wget` `curl` `tar` `jq`（安装脚本会尽量自动补齐）

### 2.2 开发环境（改代码）

- 任意能运行 `bash` 的开发机（Linux / macOS / WSL 推荐）
- 建议安装：
  - `shellcheck`
  - `shfmt`
- 可选：
  - 一台测试 VPS（用于真实验证 `sb add` / `sb restart`）

---

## 3. 快速安装（用户）

```bash
bash <(curl -s -L https://raw.githubusercontent.com/LuoPoJunZi/sing-box/main/install.sh)
```

备用：

```bash
bash <(curl -s -L https://github.com/LuoPoJunZi/sing-box/raw/main/install.sh)
```

安装后常用命令：

```bash
sb          # 打开主菜单
sb help     # 查看帮助
sb version  # 查看版本
sb status   # 查看运行状态
```

---

## 4. 常用命令（用户）

| 命令 | 说明 |
| --- | --- |
| `sb a <protocol>` | 添加节点，例如 `sb a reality` |
| `sb i <name>` | 查看单节点信息 |
| `sb c <name>` | 更改节点配置 |
| `sb d <name>` | 删除节点 |
| `sb sub` | 生成订阅 |
| `sb all` | 列出所有节点链接 |
| `sb log` | 查看日志 |
| `sb update [core|sh|caddy|cloudflared] [ver]` | 安全更新组件，失败自动回滚 |
| `sb doctor` | 系统诊断（环境/颜色/依赖/服务/端口/配置/网络/客户端兼容） |
| `sb dry-run <command> [args...]` | 预演命令，不执行写入/重启 |
| `sb dry-run uninstall` | 预览完全卸载范围，不执行删除 |
| `sb manifest [summary|list|raw]` | 查看安装清单摘要、明细或原文 |
| `sb backup list` | 查看配置快照 |
| `sb backup create [reason]` | 手动创建快照 |
| `sb rollback [snapshot_id]` | 回滚到快照 |
| `sb domain list` | 查看 Reality 域名池 |
| `sb domain add <domain> [weight] [region]` | 添加域名到域名池 |
| `sb domain del <domain>` | 从域名池移除域名 |
| `sb domain test [region] [domain]` | 做健康检查 |
| `sb domain pick [region]` | 预览自动选择结果 |

### 4.1 节点导出兼容

- VLESS/Reality、VMess、Trojan、Hysteria2、TUIC、Shadowsocks 和 SOCKS 分享内容会统一转义备注、路径和认证信息。
- Reality 链接包含 `sni`、`pbk`、`sid` 和 `fp`；域名 TLS 节点显式包含 SNI。
- Trojan 和 VMess-QUIC 只使用 `pcs` 固定证书，不再导出 `insecure/allowInsecure`。
- Hysteria2 按官方格式使用 `insecure=1 + pinSHA256`；TUIC 通用链接使用 `insecure=1 + pcs`。这两类链接不会允许缺少固定指纹的单独 `insecure`。
- v2rayN 的 sing-box 出站暂不会把 URI 的 `pcs` 映射为 sing-box 公钥指纹，因此 `sb info <配置名>` 会继续输出 `certificate_public_key_sha256` 安全配置片段。
- 客户端建议至少使用 v2rayN `7.24.9` 和 Xray-core [`26.10.21`](https://github.com/XTLS/Xray-core/releases/tag/v26.10.21)；后者是 eMudhra 证书事件紧急安全更新，已撤下的 `26.10.10` / `26.10.17` 不应继续使用。最新正式版为 [`26.12.31`](https://github.com/XTLS/Xray-core/releases/tag/v26.12.31)，请核对客户端实际使用的内核，不能只看 GUI 版本。Reality 分享继续使用 `fp=chrome`，由客户端选择对应指纹；Xray 的 XDRIVE 不属于本项目 sing-box 服务端功能。
- 截至 2026-12-31，v2rayN [`7.25.6`](https://github.com/2dust/v2rayN/releases/tag/7.25.6) 仍是支持并锁定 sing-box 1.14 配置范围的稳定版；[`8.0.7`](https://github.com/2dust/v2rayN/releases/tag/8.0.7) 尚属预发布版，不将新版本号视为 URI 证书固定映射已经验证。切换内核前仍需按上方提示手动配置证书固定；若在客户端启用订阅域名预解析，请确认 TLS 节点的 `sni` 仍保持原域名。本次不改变现有分享链接字段。 [新版 Xray 节点检查](https://github.com/2dust/v2rayN/commit/d683298155bd35651fcbaaff26da6598497bf1d3) 会筛选缺少安全传输或加密保护的公网 VLESS/Trojan 节点。脚本导出的这两类链接均带 `security=tls` 或 `security=reality`，回归测试检查这些字段，尚未实测客户端导入。
- 如果证书指纹无法计算，脚本会拒绝生成该节点的 URL、二维码和订阅条目，不会退回到不验证证书。
- 脚本更新后，客户端中已经导入的旧节点不会自动刷新；请重新运行 `sb url <配置名>` 或重新生成订阅后导入。

兼容实现参考 [v2rayN allowInsecure 迁移说明](https://github.com/2dust/v2rayN/discussions/9460)、[v2rayN 7.24.9](https://github.com/2dust/v2rayN/releases/tag/7.24.9)、[v2rayN 7.25.6](https://github.com/2dust/v2rayN/releases/tag/7.25.6)、[Xray-core v26.10.21 安全更新](https://github.com/XTLS/Xray-core/releases/tag/v26.10.21)、[Xray 证书固定安全公告](https://github.com/XTLS/Xray-core/security/advisories/GHSA-5wf9-h793-w73c)、[Xray 分享链接规范](https://github.com/XTLS/Xray-core/discussions/716)、[Hysteria2 URI Scheme](https://v2.hysteria.network/docs/developers/URI-Scheme/) 和 [sing-box TLS](https://sing-box.sagernet.org/configuration/shared/tls/)。

### 4.2 安全更新与 sing-box 1.14 兼容

- 官方组件从 GitHub Release 下载，并校验 Release 资源的 SHA-256；校验值缺失或不匹配时不会替换本机文件。
- 核心和 Caddy 更新会先校验候选文件及现有配置，替换后检查服务状态，异常时自动恢复旧版本。
- 脚本更新会保留安装清单、配置快照和 Reality 域名池数据；cloudflared 更新后会检查已有隧道服务。
- cloudflared 最低安全版为 `2026.10.4`，推荐验证基线更新为 [`2026.12.2`](https://github.com/cloudflare/cloudflared/releases/tag/2026.12.2)：`10.2` 修复 [eMudhra 证书信任](https://blog.cloudflare.com/emudhra-certificate-compromise/)，`10.4` 修复 [metrics 调试接口泄露命令行凭据](https://github.com/cloudflare/cloudflared/commit/8cc81c7fcc)，`10.7` 修复 [HTTP/2 并发流限制回归](https://github.com/cloudflare/cloudflared/commit/87dfe005f2)，`11.0`—`11.2` 包含 [Access 矩阵参数绕过修复](https://github.com/cloudflare/cloudflared/commit/3106f94)、[OpenTelemetry 1.47.0 内存限制修复](https://github.com/cloudflare/cloudflared/commit/1d50650)、[QUIC 流协议版本完整读取修复](https://github.com/cloudflare/cloudflared/commit/710d9f8)，`12.0` 补充 `TUN-11063`/`TUN-11509` 改进，`12.1`—`12.2` 升级至 Go `1.27.5` 与 `x/net v0.64.0`、强制边缘连接最低 TLS 1.3、移除旧草案曲线并加入可选 `--pq` 后量子 `ML-DSA-44` 证书认证（Beta）。安装/更新会拒绝低于安全线、未知/预发布及原有 `2026.8.0/2026.8.1` 路径故障版本；已有合规二进制不会静默替换。
- 新建 CFtunnel 服务使用 `/etc/sing-box/cftunnel/<端口>.token`（目录 `0700`、文件 `0600`、root 持有）和官方 `--token-file` 参数，token 不再写入服务启动命令；metrics 显式绑定 `127.0.0.1:0`，关闭自动更新。凭据纳入安装清单及节点删除/卸载清理；启动失败清理本次新建的服务和凭据。已有同名服务不覆盖、不自动迁移；doctor 只读检查旧 token 用法、受管凭据权限和 metrics 配置，不打印 token 或访问调试接口。请在维护窗口核对自定义覆盖和实际监听，静态检查不等于运行进程已安全迁移。
- 上游 [Docker bridge/QUIC 崩溃 (#1737)](https://github.com/cloudflare/cloudflared/issues/1737) 已于 2026-12-23 因 `2026.12.1+` 更换 QUIC 库关闭，但原复现环境尚未确认，脚本保留对应日志诊断；[`auto` 不回退 HTTP/2 (#1736)](https://github.com/cloudflare/cloudflared/issues/1736) 与 [首次连接注册超时退出 (#1815)](https://github.com/cloudflare/cloudflared/issues/1815) 仍为开放状态，保留重启次数和日志诊断，不自动降级、切换协议或重启现有隧道。
- Caddy 稳定基线更新为 [`2.11.9`](https://github.com/caddyserver/caddy/releases/tag/v2.11.9)，覆盖 [`2.11.8` 的 Host/路径处理和代理头安全修复](https://github.com/caddyserver/caddy/releases/tag/v2.11.8)，并修复其 PHP 目录索引回归。脚本默认生成反向代理，不使用 PHP、文件服务或 mTLS；自定义路径、请求体限制和冲突的 mTLS 策略需重新验证。更新先用候选二进制校验现有配置，失败即停止；保留 `2.11.6` 长连接回归禁用规则。升级应先隔离验证，再安排维护窗口。
- cloudflared 运行时若出现 `Incoming request ended abruptly: context canceled` 或 `Request failed`，doctor 会提示检查 HTTP、WebSocket、POST 和大响应完整性，并关联上游 #1852/#1861。#1854 的 16 KiB 数据错位报告无法仅凭日志排除，维护窗口可显式使用 `--protocol http2` 做对照，脚本不自动切换现有隧道。
- `sb doctor` 对 [Linux IPv4 TCP 漏洞 CVE-2026-98432](https://ubuntu.com/security/CVE-2026-98432) 和 [TCP 绑定缓存本地端口劫持漏洞 CVE-2026-143532](https://www.cve.org/CVERecord?id=CVE-2026-143532)（多用户/共享容器宿主机重点关注）只读报告运行内核、对应已安装包和发行版公告，补丁状态保持“未核实”。发行版回补、Livepatch 和容器宿主机需另行核查，不能仅凭 `uname -r`、已安装新内核或没有待重启标记认定已修复。[仅禁用 MPTCP 不能完整缓解](https://access.redhat.com/security/vulnerabilities/RHSB-2026-016)；诊断不更新或重启内核、不修改 sysctl、防火墙和服务，实际修补需另行安排维护窗口。
- `sb doctor` 会区分 sing-box 最低兼容版 `1.13.19` 和推荐稳定版 `1.14.12`，并按文件列出旧 DNS server、FakeIP、DNS 规则、缓存字段、远程规则集 HTTP 客户端、内联 ACME、Reality 客户端认证冲突及已移除的 `ccm`/`ocm` 服务等兼容风险。
- 普通主配置 `dns.servers[].address` 可由 `sb update core` 安全迁移；特殊 DNS server、节点目录中的旧 DNS 格式或 1.14 冲突规则会在更新前被阻止并要求手动处理。
- 推荐稳定版 [sing-box 1.14.12](https://github.com/SagerNet/sing-box/releases/tag/v1.14.12) 涵盖 `1.14.10` 移除弃用 `ccm`/`ocm` 服务（升级预检会定位并阻止含这两类服务的配置，不自动改写）及 `1.14.12` 的 FakeIP、WebSocket Host 回退、Tailscale SSH 与 OpenConnect 修复；`1.15.0-beta.7` 仍属预发布，默认只跟随正式版。自定义 Reality 入站如果也启用了 TLS 客户端证书认证，先执行 `sb doctor` 查找冲突文件，升级至 `1.14.9` 及以上时预检会停止更新，请按实际认证需求调整配置，脚本默认生成的节点没有这两类冲突。
- Reality 存在 [上游 #4610](https://github.com/SagerNet/sing-box/issues/4610) 报告：已复核的 `1.14.2`—`1.14.4`、`1.14.6`、`1.14.7`、`1.14.9`、`1.14.12`、`1.15.0-alpha.10`、`alpha.12` 和 `alpha.13` 保留有问题的 uTLS 回退实现；官方 `1.14.12` 在本地明文/错误 SNI 回环测试中仍为 `XFAIL/NOT FIXED`。客户端握手兼容修复不能当作服务端 EOF 已修复。其他版本明确显示“尚未复核”，不把未列出的版本当作已修复。更换 SNI、Short ID 或缩短握手超时不能当作根治，doctor 不进行公网探测或修改节点。
- `sb doctor` 独立检查本地二进制的 Go/x/net 编译信息，针对 [GO-2026-6603](https://pkg.go.dev/vuln/GO-2026-6603) 和 [GO-2026-6617](https://pkg.go.dev/vuln/GO-2026-6617) 提示 HTTP/2 风险（基线为 Go `1.26.9`/`1.27.2+` 与 `x/net v0.60.0`），并单独提示 [GO-2026-6859 / CVE-2026-97054](https://pkg.go.dev/vuln/GO-2026-6859) 的 HTTP/1 `MaxBytesReader` 补丁基线（Go `1.26.11`/`1.27.4+`）及 `x/net v0.62.0` 的 `x/net/html` 修复范围。另行检查 gRPC `v1.83.2+`、go-jose/v4 `v4.1.6+` 公告基线；go-jose/v3 无已复核的 JWK 修复版。缺失、预发布、冲突及本地/分叉替换均不作为安全通过。对应公告分别涉及 HTTP/2 帧处理、条件性的路径授权/xDS 和不可信 JWE/JWK 解析；模块存在不等于节点可被利用，需按实际调用核查。[gRPC 公告](https://github.com/grpc/grpc-go/security/advisories/GHSA-vp52-pcj8-j9qc)、[JOSE 公告](https://github.com/go-jose/go-jose/security/advisories/GHSA-mgcc-cww5-fp2q)。
- [12 月 Go 安全公告](https://groups.google.com/g/golang-announce/c/m-SiZ8ZdQyI) 涉及 HTTPS 代理、域名转换、JSON 解码、multipart、媒体类型解析和反向代理。`sb doctor` 分别核对 Go `1.26.12` / `1.27.5+` 及 `x/net v0.64.0`（[IDNA](https://pkg.go.dev/vuln/GO-2026-7051)、[HTTP/2](https://pkg.go.dev/vuln/GO-2026-7052)）。需结合构建选项和实际调用路径评估风险。
- `sb doctor` 通过 systemd 和 `/proc` 只读采样主进程的 RSS、文件描述符和 TCP 状态。描述符达到软上限的 80%，或 `FIN-WAIT-2` 与 `CLOSE-WAIT` 合计至少 100 且不少于已建立连接数时会提示复查。请分时比较变化趋势，单次采样不能确认[上游 #4780](https://github.com/SagerNet/sing-box/issues/4780) 所述的泄漏。权限不足或采样失败时显示未核实。
- 经摘要校验的官方 Windows 和 Linux amd64 二进制副本中，cloudflared `2026.12.2` 已达 Go `1.27.5`、`x/net v0.64.0`、`gRPC v1.83.2`、`go-jose/v4 v4.1.6` 基线；sing-box `1.14.12` 已升至 Go `1.26.12`（包含 `http2legacy` 构建标签），但 `x/net v0.58.0`、`gRPC v1.79.1`、`go-jose/v4 v4.1.3` 仍低于已复核依赖基线；Caddy `2.11.9` 仍为 Go `1.27.3` / `x/net v0.60.0` / `go-jose/v3 v3.0.5`。其他平台及自定义构建需查实际元数据；组件版本、原生输出缺失或兼容测试通过均不代表安全根治，不自动重编译、停用协议或重启业务。
- Caddy 使用只读 `build-info`，sing-box 使用 `version`。缺失信息、自定义替换或预发布工具链均显示“未核实”；可在隔离开发机用 `go version -m <二进制副本>` 补查完整依赖，不要求服务器安装 Go。doctor 不自动调用 Go，避免工具链下载、遥测或缓存写入；此检查不是完整漏洞扫描。
- doctor 另行检查 [eMudhra 事件的 Go 补丁](https://go.dev/blog/emudhra-incident)：Go `1.26.10` 或 `1.27.3+`。旧的 HTTP/2 补丁线与证书拒信任补丁线分别判断；系统 CA、自定义 CA 和应用内置证书库仍需按发行版/应用公告检查。下载摘要与元数据来自 HTTPS，同渠道 SHA-256 不能替代可信的 TLS 路径。doctor 不修改信任库、不自动联网测试；浏览器或 curl 拒绝问题证书，不代表其他程序也安全。
- sing-box 1.15 的新字段 [`certificate_sha256`](https://sing-box.sagernet.org/configuration/shared/tls/#certificate_sha256) 固定完整 DER 证书，与固定公钥的 `certificate_public_key_sha256` 不同。1.14 配置继续使用现有 SPKI 片段，不提前写入新字段、不创造 URI 参数；待上游稳定发布和客户端映射验证后再启用。

---

## 5. 仓库结构（开发者必读）

详细的模块边界、初始化规则、测试分层和实测性能见 [架构指南](docs/ARCHITECTURE.md)。

```text
.
├─ install.sh                         # 一键安装入口，负责下载、安装、初始化服务
├─ sing-box.sh                        # 安装后的 CLI 入口，最终调用 src/init.sh
├─ README.md                          # 中文说明文档
├─ README.en.md                       # English documentation
├─ CONTRIBUTING.md                    # 贡献与开发约定
├─ docs
│  └─ VPS_REGRESSION.md               # 真实 VPS 回归测试清单
├─ scripts                           # lint、测试、结构检查与性能基准入口
│  ├─ lint.sh
│  ├─ test.sh
│  ├─ benchmark-doctor.sh
│  └─ check-*.sh
├─ tests
│  ├─ unit/                          # 单元测试
│  ├─ integration/                   # 生产生成器、更新回滚、真实核心
│  ├─ fixtures/                      # 固定测试输入
│  └─ e2e/                           # 真实 VPS smoke 和 CLI 回归
├─ .github
│  └─ workflows
│     ├─ lint.yml                     # GitHub Actions: Shell Lint
│     └─ release.yml                  # GitHub Actions: Auto Release
└─ src
   ├─ init.sh                         # 初始化全局变量、路径、运行状态并加载 core
   ├─ core.sh                         # 模块加载顺序 + 对外兼容包装函数
   ├─ utils.sh                        # 安装期/运行期共享工具加载入口
   ├─ help.sh                         # help/about 文档输出
   ├─ caddy.sh                        # Caddy 配置生成与维护
   ├─ import.sh                       # 外部配置导入逻辑
   ├─ lib                             # 跨安装期和运行期复用的公共库
   │  ├─ crypto.sh                    # UUID、Reality keypair 等生成辅助
   │  ├─ download.sh                  # GitHub Release 元数据与 SHA-256 下载校验
   │  ├─ firewall.sh                  # 防火墙端口记录与清理
   │  ├─ fs.sh                        # 文件/目录安全操作与清单记录
   │  ├─ json.sh                      # jq 写入、配置校验辅助
   │  ├─ manifest.sh                  # 安装清单记录与读取
   │  ├─ net.sh                       # IP 获取、端口检测、端口分配
   │  ├─ systemd.sh                   # systemd service 写入与清理
   │  └─ tunnel.sh                    # Cloudflare Tunnel 辅助
   └─ core                            # 业务核心目录，按职责拆分
      ├─ admin
      │  ├─ dispatch.sh               # CLI/menu 统一命令分发
      │  ├─ menu.sh                   # 主菜单展示和输入
      │  ├─ menu_actions.sh           # 菜单选项到命令的映射
      │  ├─ uninstall.sh              # 完全卸载流程
      │  └─ update.sh                 # core/script/caddy/cloudflared 事务更新
      ├─ domain
      │  ├─ cli.sh                    # sb domain 子命令
      │  ├─ health.sh                 # DNS/TCP/TLS 健康检查和缓存
      │  ├─ pick.sh                   # Reality SNI 自动选择
      │  ├─ pool.sh                   # 内置/自定义/禁用域名聚合
      │  └─ store.sh                  # 域名池本地文件初始化
      ├─ env
      │  ├─ defaults.sh               # 协议列表、修改项、内置 Reality 域名池
      │  └─ status.sh                 # 只读运行状态探测
      ├─ node
      │  ├─ add.sh                    # 添加节点主流程
      │  ├─ create.sh                 # 写入 sing-box JSON 配置
      │  ├─ protocol.sh               # 写入参数标准化
      │  ├─ build.sh                  # 安全 JSON 序列化
      │  ├─ delete.sh                 # 删除节点配置
      │  ├─ change.sh                 # 修改节点主流程
      │  ├─ add/prepare.sh            # 添加节点前的参数准备
      │  └─ change/actions.sh         # 端口/密钥/SNI 等修改动作
      ├─ query
      │  ├─ info.sh                   # 节点信息展示
      │  ├─ parse.sh                  # 配置读取和字段解析
      │  ├─ read.sh                   # 一次读取节点字段，纯查询协议解释
      │  ├─ tls_pin.sh                # TLS 证书固定指纹提示
      │  └─ url.sh                    # URL/二维码/全部节点输出
      ├─ runtime
      │  ├─ cron.sh                   # 自动维护任务
      │  ├─ doctor.sh                 # 系统诊断
      │  ├─ doctor/                   # 按职责分组的诊断实现
      │  ├─ bootstrap.sh              # 显式证书初始化和服务修复
      │  ├─ manifest.sh               # 安装清单展示
      │  ├─ rollback.sh               # 快照回滚
      │  ├─ service.sh                # 启动/停止/重启服务
      │  └─ snapshot.sh               # 快照创建和列表
      ├─ sub/generate.sh              # 订阅生成
      ├─ ui
      │  ├─ output.sh                 # 输出、列表、暂停、页脚
      │  └─ prompt.sh                 # 协议选择、配置选择、通用输入
      ├─ utils
      │  ├─ bbr.sh                    # BBR 开启
      │  ├─ dns.sh                    # DNS 设置
      │  ├─ download.sh               # 版本获取与下载
      │  └─ log.sh                    # 日志查看
      └─ validate/input.sh            # 域名、端口、UUID、路径校验
```

### 5.1 模块职责速查

- `src/core/domain/`：Reality 域名池、权重、健康检查、自动选择
- `src/core/runtime/`：诊断、快照、回滚、服务、Cron
- `src/core/query/`：配置解析、节点展示、URL/二维码输出、客户端 TLS 指纹提示
- `src/core/node/`：节点新增、修改、删除
- `src/core/admin/`：菜单展示、菜单动作映射、CLI 分发、更新、卸载
- `src/core/env/`：常量、协议列表、默认值
- `src/core/ui/`：UI 输出、交互输入、暂停、页脚
- `src/core/validate/`：输入和端口校验
- `src/core/sub/`：订阅生成
- `src/lib/`：安装期与运行期共享工具库
- `src/core/utils/`：下载、BBR、日志、DNS 等运行期工具

说明：

- 旧编号模块已经移除，现在由 `src/core.sh` 直接加载目录化模块。
- 主菜单和命令层已经分离：`menu.sh` 只负责显示和读取选择，`menu_actions.sh` 把选择转换成命令，`dispatch.sh` 统一执行命令。
- 新增能力时优先放到对应模块目录，不建议继续新增大而全的单文件。

---

## 6. 调用链路（理解代码最快方式）

执行 `sb add reality` 时，路径如下：

1. `sing-box.sh` 接收参数
2. `src/init.sh` 初始化环境并加载核心
3. `src/core.sh` 加载模块并提供兼容包装
4. `src/core/admin/dispatch.sh` 路由命令
5. `src/core/node/` 处理写入
6. `src/core/query/` 生成展示和 URL

简单原则：

- 分发逻辑在 `src/core/admin/dispatch.sh`
- 写入逻辑在 `src/core/node/`
- 查询展示在 `src/core/query/`
- 不要把分发、写入、查询混在同一个改动里

---

## 7. 新人接手开发流程（推荐）

### 7.1 第一次克隆后做什么

```bash
git clone https://github.com/LuoPoJunZi/sing-box.git
cd sing-box
```

阅读顺序建议：

1. `README.md`
2. `CONTRIBUTING.md`
3. `src/core/README.md`
4. `src/core/admin/dispatch.sh`
5. 目标模块（例如 `src/core/node/`）

### 7.2 第一个改动怎么做

示例：你要改 `Reality` 新增参数

1. 在 `src/core/admin/dispatch.sh` 确认命令入口
2. 在 `src/core/node/` 修改入参解析和写入逻辑
3. 在 `src/core/query/` 确认 URL/展示同步
4. 若新增默认项，更新 `src/core/env/`
5. 更新帮助文档（`help.sh`）

### 7.3 本地检查

完整开发测试需要 Node.js 18+，以及 Bash、jq、OpenSSL、固定版本的 ShellCheck/shfmt；Node 仅供开发夹具使用，不是 VPS 运行依赖。

```bash
bash scripts/lint.sh
bash scripts/check-release.sh
bash tests/integration/test-sing-box-release.sh
bash tests/e2e/smoke.sh
bash tests/e2e/regression-cli.sh
# 可选：真实环境下
bash tests/e2e/smoke-reality.sh
```

`test-sing-box-release.sh` 会下载并校验当前推荐稳定核心，然后检查 DNS 迁移结果与代表节点配置；需要访问 GitHub Release。`smoke-reality.sh` 会创建并删除 Reality 测试节点，请只在测试机执行。

额外的 `bash tests/integration/test-upstream-runtime.sh` 只使用临时文件和回环监听，检查实际生成的 Caddy 配置与 65 秒空闲流、VMess/VLESS 的 smux/yamux/h2mux 并发复用、WS 分片与 ping/pong、TCP DNS 并发及复用，以及 Reality EOF。开发夹具会直接只读解析已校验的现代 Go PE/ELF 二进制副本，核对嵌入依赖，不执行 Go 或被检查文件；旧格式、缺失、损坏或歧义保持未核实，此读取器不接入服务器 doctor。DNS 测试允许有界重试并打印请求数，不作零重试或吞吐结论。Linux CI 设置 `UPSTREAM_CLOUDFLARED_ISOLATED=1`，在独立网络命名空间内用假边缘核对 HTTP/2 SETTINGS 和 metrics 不泄露测试凭据；需要 `sudo`、`unshare`、`ip`，不建立公网隧道。Windows 不运行这个 Linux 子测试，不能替代 Linux CI 验收。`UPSTREAM_REALITY_REQUIRE_FIXED=1` 开启严格修复验收，官方 `1.14.9` 仍会失败。
完整 VPS 回归清单见 [docs/VPS_REGRESSION.md](./docs/VPS_REGRESSION.md)。

如果只想安全检查只读命令，运行：

```bash
bash tests/e2e/regression-cli.sh
```

`regression-cli.sh` 会同时执行 `NO_COLOR=1 sb doctor`、`sb manifest` 和 `sb dry-run uninstall`，用于确认诊断输出、安装清单展示和卸载预演都能在真实环境下正常工作；普通 `sb doctor` 会展示终端颜色样例，并检查协议身份字段、TLS 文件和证书固定状态。回归脚本会按“协议 + 传输方式”各抽查一个代表节点的 `info/url` 输出。

如果在一次性测试 VPS 上允许创建快照，运行：

```bash
ALLOW_WRITES=1 bash tests/e2e/regression-cli.sh
```

---

## 8. Reality 域名池开发说明

`src/core/domain/` 提供了四类能力：

1. 域名池聚合：内置 + 自定义
2. 加权选择：高权重域名更容易被挑中
3. 健康探测：DNS / TCP443 / TLS 探针（按可用工具降级）
4. 最近避让：避免连续重复同一 SNI

存储文件位于：`$is_sh_dir`（默认 `/etc/sing-box/sh`）

- `domain_custom.list`
- `domain_disabled.list`
- `domain_health.cache`
- `domain_recent.list`

如果你要扩展策略（比如按运营商/ASN），优先从 `src/core/domain/` 扩展，不要把策略散落到查询或写入模块。

---

## 9. CI、发布与版本

### 9.1 CI

- `.github/workflows/lint.yml`
- 执行：`shellcheck` + `shfmt` + 结构/分享链接/发布检查 + 推荐 sing-box 真实核心配置校验

### 9.2 发布

- `.github/workflows/release.yml`
- 从 `src/init.sh` 的 `is_sh_ver` 提取版本
- 版本号使用 `v年.月.日`：两位年份、不补零的月份和日期，例如 `v26.7.15`
- 同一天只发布一个版本；当天的修改应在发布前合并到同一份 Release Notes
- 从 `RELEASE_NOTES.md` 中提取当前版本的 `### 主要变化`
- 若 tag 不存在则自动打包发布

发布前请确认：

1. `is_sh_ver` 已更新
2. `RELEASE_NOTES.md` 已添加对应版本的 `### 主要变化`
3. `bash scripts/check-release.sh` 通过
4. 本地 lint/smoke 通过
5. README 和 help 文档同步
6. VPS 回归清单已按风险选择执行

如果要在发版前确认本地没有同名 tag，可执行：

```bash
RELEASE_CHECK_STRICT_TAG=1 bash scripts/check-release.sh
```

---

## 10. 常见开发任务改哪里

### 新增命令

- 分发：`src/core/admin/dispatch.sh`
- 帮助：`help.sh`
- 必要时增加模块函数，再在 `core.sh` 增加包装

### 新增协议字段

- 默认值与列表：`src/core/env/`
- 写入：`src/core/node/`
- 展示/URL：`src/core/query/`
- 校验：`src/core/validate/`

### 服务行为修改

- 服务控制：`src/core/runtime/`
- systemd 模板：`src/lib/systemd.sh`
- 下载逻辑：`src/core/utils/download.sh`

---

## 11. 常见问题（开发视角）

### Q1: 为什么改了命令但菜单不生效？

先检查 `src/core/admin/dispatch.sh` 是否接入分发，再检查 `src/core.sh` 是否有包装函数。

### Q2: 为什么 URL 显示不对但配置文件是对的？

配置文件写入在 `src/core/node/`，URL 组装在 `src/core/query/`，两边都要改。

### Q3: 为什么 lint 通过但运行异常？

Shell 项目容易出现运行时依赖问题（`jq`/`openssl`/`timeout` 等），请在真实 Linux 环境做 smoke。

### Q4: 我只想临时禁用某个 Reality 域名？

直接执行：

```bash
sb domain del example.com
```

对内置域名，这会写入禁用清单，不会改动源码。

---

## 12. 安全与运维提醒

- 生产机不要随意执行来源不明脚本
- 官方组件下载必须保留 HTTPS 证书验证和 SHA-256 校验，不要恢复 `--no-check-certificate`
- 改动涉及 `rm -rf`、`systemctl disable`、`crontab -` 时必须二次确认
- 提交 PR 前请说明风险和回滚方式

---

## 13. 贡献与致谢

<table>
  <tr>
    <td align="center" width="260" valign="top" nowrap>
      <a href="https://github.com/LuoPoJunZi">
        <img src="https://github.com/LuoPoJunZi.png?size=96" width="72" alt="LuoPoJunZi"><br>
        <strong>LuoPoJunZi</strong>
      </a><br>
      <sub>sing-box 项目维护者</sub>
    </td>
    <td align="center" width="260" valign="top" nowrap>
      <a href="https://github.com/233boy/sing-box">
        <img src="https://github.com/233boy.png?size=96" width="72" alt="233boy"><br>
        <strong>233boy</strong>
      </a><br>
      <sub>上游 sing-box 脚本原作者</sub>
    </td>
  </tr>
</table>

- 贡献指南见 [CONTRIBUTING.md](./CONTRIBUTING.md)
- 核心项目：`SagerNet/sing-box`
- 本项目基于 233boy 生态做重构与扩展
- 开源协议：`GPL v3`
