# OpenWrt Build

通过 GitHub Actions 基于统一的 ImmortalWrt 官方 `openwrt-25.12` 上游，为红米 AX6 与 AX6000 构建固件，在上游配置基础上叠加指定插件、自定义文件和统一登录信息，完成构建与 Releases 发布。

每个构建目标独立维护设备配置和文件覆盖；公共插件与通用文件集中管理。Passwall、daed 两个开关独立生效，可关闭、单独启用或同时启用。

## 支持目标

| 构建目标 | 上游仓库 | 分支 | 镜像 |
| --- | --- | --- | --- |
| `redmi_ax6_immortalwrt_official` | [immortalwrt/immortalwrt](https://github.com/immortalwrt/immortalwrt) | `openwrt-25.12` | AX6 stock/自定义 U-Boot 布局、expand 布局 |
| `redmi_ax6000_immortalwrt_official` | [immortalwrt/immortalwrt](https://github.com/immortalwrt/immortalwrt) | `openwrt-25.12` | AX6000 ubootmod |

两个目标统一使用 [immortalwrt/immortalwrt](https://github.com/immortalwrt/immortalwrt) 的 `openwrt-25.12`（内核 6.12），由最小设备选择和 `make defconfig` 生成上游默认配置。AX6 使用开源 `ath11k` 无线驱动，AX6000 使用开源 `mt76`（`kmod-mt7915e`）无线驱动，均不含 `qca-nss-drv` / `qca-nss-ecm` 硬件加速卸载，转发流量走 netfilter，`wrtbwmon` / `wechatpush` 的流量统计与 OAF 过滤无需再停用 ECM，也避免 AX6000 闭源 MTK 无线驱动的兼容与安全问题。

AX6 目标选择 `redmi_ax6`（OpenWrt expand 布局，原厂 U-Boot 下用 ubiformat/sysupgrade 安装）与 `redmi_ax6-stock`（stock/自定义 U-Boot 布局，使用 SMEM 分区表）两个镜像；AX6000 目标按现有设备布局仅选择 `xiaomi_redmi-router-ax6000-ubootmod`（OpenWrt U-Boot 布局）镜像。刷机时请选择与设备型号、Bootloader 和分区布局匹配的镜像：刷入过天灵等大分区 U-Boot 的 AX6 请使用 `redmi_ax6-stock` 镜像（首次在 U-Boot 网页刷 `squashfs-factory.ubi`，之后在 LuCI 用 `squashfs-sysupgrade.bin` 升级）；未改 U-Boot、按原厂 U-Boot 安装 OpenWrt 的 AX6 使用 `redmi_ax6` 镜像。

## 开始构建

### 1. 准备仓库与凭据

Fork 本仓库，并在 **Actions** 页面启用工作流。进入 **Settings → Secrets and variables → Actions → New repository secret**，配置以下 Secrets（共 8 个名称，单次构建设备只需其中对应的一项热点预置）：

| Secret | 必填范围 | 内容 |
| --- | --- | --- |
| `DDNSTO_TOKEN` | 所有构建 | DDNSTO Token |
| `WXPUSHER_TOKEN` | 所有构建 | WxPusher 应用 Token，以 `AT_` 开头 |
| `WXPUSHER_UIDS` | 所有构建 | 单个 WxPusher 用户 UID，以 `UID_` 开头 |
| `WECHATPUSH_SC3KEY` | 所有构建 | 微信推送的 sc3key |
| `WECHATPUSH_SC3UID` | 所有构建 | 微信推送的 sc3uid |
| `OPENLAB_TOKEN` | 所有构建 | OpenAirLab 私有仓库（`aguowork/openairlab`）的只读 Fine-grained PAT：Repository access 只选 `aguowork/openairlab`，Repository permissions → `Contents: Read-only`；`prepare.sh` 用它经 HTTPS 拉取该仓库 |
| `WX_PRESET_AX6000` | 构建 AX6000 时 | AX6000 简路由热点库 JSON 数组（按优先级顺序排列），写入 `/etc/config/wxwireless`，不进公开仓库文件 |
| `WX_PRESET_AX6` | 构建 AX6 时 | AX6 简路由热点库 JSON 数组（格式同上） |

`WX_PRESET_AX6000` / `WX_PRESET_AX6` 的 JSON 格式示例（首元素为首选中继热点；`encryption` 支持 `psk2`、`sae`、`sae-mixed`、`none`、`owe`，`band` 填 `5g` 或 `2g`）：

```json
[{"ssid":"上级WiFi名","password":"上级WiFi密码","encryption":"psk2","band":"5g"},{"ssid":"备用热点","password":"备用密码","encryption":"psk2","band":"2g"}]
```

以上凭据写入生成的固件（通过公开 Releases 分发前，请确认这些凭据适合随固件一起提供）。简路由主仓 `aguowork/VUE-OpenWrt-Wireless` 为公开仓库，由 `feeds/custom.conf` 匿名 HTTPS 直接拉取，无需额外配置任何 Secret。

### 2. 运行工作流

1. 打开 **Actions → 构建并发布 OpenWrt → Run workflow**。
2. 选择构建目标，按需勾选 Passwall 和大鹅 Dashboard（daed）；两项默认关闭。简路由每次构建自动拉取主仓 `main` 分支最新代码，无需额外输入。
3. 运行后等待编译、镜像检查及发布完成。
4. 在 **Releases** 下载对应构建的固件及附件。

工作流运行在 Ubuntu 24.04。源码与软件源网络操作最多尝试三次；并行编译失败后会以单线程输出详细日志重试。进入编译阶段后，即使编译失败也会尝试保存已有的编译缓存。

失败时先查看运行日志；Actions 附件 `build-logs-<构建目标>-<尝试次数>` 保存实际配置、源码与软件源锁定信息及其他诊断文件，保留 7 天。准备、配置解析、下载和编译的完整文本日志可直接从运行页面下载。

## 默认设置与插件

首次刷入或恢复出厂设置后的登录信息：

| 项目 | 默认值 |
| --- | --- |
| 管理地址 | `http://192.168.169.1` |
| 用户名 | `root` |
| 密码 | `password..` |

默认密码取自 [configs/root-password.txt](configs/root-password.txt)，固件登录密码与 Releases 说明中的默认密码都由该文件生成，修改密码只需改这一处。首次登录后请修改默认密码。

### 网络默认设置

首次启动的 `uci-defaults` 脚本在设备脚本（`files/ax6immortalwrt_official`、`files/ax6000immortalwrt_official`）和公共脚本（`files/common/etc/uci-defaults/995-net-ipv6-dns`）中统一完成以下设置：

- **IPv6（NAT66）**：在防火墙 wan 区加入 `wan6`/`wwan`/`wwan6` 并开启 `masq6`；公共脚本设置 `dhcp.lan` 的 `dhcpv6=server`、`ra=server`、`ra_default=1`，由 odhcpd 向 LAN 与 2.4G WiFi 设备下发 IPv6 地址与默认路由。当简路由启用无线中继 STA 时，`bootstrap.sh` 自动创建跟随 `wwan` 的 `wwan6`（DHCPv6 客户端、不请求前缀）。适用于上游只下发 ULA 前缀、不支持前缀委派（PD）的网络环境。
- **DNS**：`dnsmasq` 设置 `noresolv=1`，固定使用 `223.5.5.5` 和 `119.29.29.29`，不再使用上游下发的 DNS。
- **AX6 无线**：按 `band` 自动识别 ath11k 射频（兜底 `radio0` 为 5G、`radio1` 为 2.4G）；5G 自动信道、`htmode=HE80`，作为中继 STA 专用射频并关闭 5G 热点；2.4G 固定 `channel=6`、`htmode=HE40`、`noscan=1`，作为设备接入热点。
- **AX6000 无线**：按 `band` 自动识别 mt76 射频；2.4G 固定 `channel=6`、`htmode=HE40`、`noscan=1`、SSID `G`，5G 自动信道、SSID `G5G`，两者均为 WPA2/WPA3 混合加密。
- **简路由无线中继预置**：由 `prepare.sh` 调用 `wx_preset.py` 根据当前目标的 `WX_PRESET_AX6000` / `WX_PRESET_AX6` Secret 生成首启 `98-wx-relay-preset` 脚本，直接写标准 UCI——把全部预置热点按顺序写入 `/etc/config/wxwireless` 热点库（`wxnet1..N`，含 `ssid/password/encryption/band/priority`），并在 `wireless.wx_relay` 写入首选 STA 段挂接 `wwan` 与 `network.wan.auto='0'`。`bootstrap.sh` 在首次启动简路由服务时幂等补齐 `wwan/wwan6`、`metric=20`、防火墙成员和信道 `auto`；仓库源码中不保存上级热点密码，也不再使用 `wifi-config.json` 或旧 cron 自动切换脚本。
- **AX6/AX6000 推送与流量**：关闭软件/硬件流量卸载（`flow_offloading=0`、`flow_offloading_hw=0`），避免已建立连接绕过 netfilter 导致流量统计与 OAF 过滤漏计；`wechatpush` 设备名分别为 `Redmi-AX6`、`AX6000`，流量异常阈值 `5M`，开启 CPU 负载/温度报警（负载 `2.0`、温度 `70℃`、持续 `120s`、静默 `3600s`）；停用独立的 `wrtbwmon` 守护进程，仅保留 `wechatpush` 按需调用的 `wrtbwmon` 命令，避免抢占 iptables 计数器。

以上设置由首次启动的 `uci-defaults` 写入，每次重新刷机或恢复出厂设置后都会重新应用。简路由预置默认优先走无线中继（`wan.auto=0`）；若设备刷机后处在搜不到任何预置热点的环境，打开 `http://192.168.169.1/wx/` 手动选择「自动获取 IP（DHCP）」即可切回有线联网。

### 公共插件

所有目标启用 LuCI 简体中文，并选择以下插件：

| 功能 | 软件包 | 来源 |
| --- | --- | --- |
| AdGuardHome 界面 | `luci-app-adguardhome` | [Kong](https://github.com/kongfl888/luci-app-adguardhome) |
| 应用过滤 OAF | `luci-app-oaf` | [small-package](https://github.com/kenzok8/small-package)，含配套后端 |
| ARP 绑定 | `luci-app-arpbind` | 上游 feeds |
| 自动重启 | `luci-app-autoreboot` | 上游 feeds |
| DDNSTO | `luci-app-ddnsto` | [linkease](https://github.com/linkease/ddnsto-openwrt-package) |
| 微信推送 | `luci-app-wechatpush` | [aguowork 分支](https://github.com/aguowork/luci-app-wechatpush) |
| 网络唤醒 | `luci-app-wol` | 上游 feeds |
| UPnP | `luci-app-upnp` | 上游 feeds |
| 网页终端 | `luci-app-ttyd` | 上游 feeds |
| 简路由 WiFi Manager（独立 `/wx/` 界面，非 LuCI） | `wx-wireless` | [VUE-OpenWrt-Wireless](https://github.com/aguowork/VUE-OpenWrt-Wireless)，由 `feeds/custom.conf` 引用并经构建钩子组装进 custom feed |

界面使用上游默认的 Bootstrap 主题（`luci-theme-bootstrap`，由 `luci` 自动选中），不安装第三方主题。

微信推送启用流量监控、主机信息检测和本地磁盘信息检测，配套 `wrtbwmon` 使用 [brvphoenix 的实现](https://github.com/brvphoenix/wrtbwmon)。AdGuardHome 使用 Kong 的 LuCI 界面，需要时在界面下载官方核心。

公共配置同时保留 `coreutils-shuf`、`coreutils-base64`，以及自定义脚本和网页需要的 Bash、curl、jq、jsonfilter、iwinfo、OpenSSL 和 LuCI 兼容库。完整清单见 [configs/common.config](configs/common.config)。

### 可选插件

| 开关 | 启用后的配置 |
| --- | --- |
| Passwall | 使用 [作者主仓库](https://github.com/Openwrt-Passwall/openwrt-passwall) 与 [官方配套 packages](https://github.com/Openwrt-Passwall/openwrt-passwall-packages)，由插件决定默认核心和依赖 |
| 大鹅 Dashboard（daed） | 使用固件上游 feeds 中的 daed，包含 dae 后端及地理数据，并补齐所需 BTF、BPF、cgroup 内核能力 |

关闭时禁用对应插件和专用后端，共享依赖继续由上游和其他插件决定。

### OpenAirLab 开放无线实验工具（mtk-zerokey + luci-app-zerokey）

[OpenAirLab](https://github.com/aguowork/openairlab) 独立仓库维护，包含两个软件包：`mtk-zerokey`（`zkctl` 命令行、MediaTek `mt_wifi` 零密钥关联/握手 PoC、中继、被动监听、抓包、主动测试、伪造热点门户）与 `luci-app-zerokey`（LuCI 页面“网络 → OpenAirLab”与 rpcd 后端）。

本仓库通过 [feeds/custom.conf](feeds/custom.conf) 引用它（`always|https://github.com/aguowork/openairlab.git|HEAD|mtk-zerokey luci-app-zerokey`），[configs/common.config](configs/common.config) 选中 `CONFIG_PACKAGE_mtk-zerokey=y` 与 `CONFIG_PACKAGE_luci-app-zerokey=y`；ax6000 与 ax6 两条固件都会带上命令行和页面。该仓库为私有仓库，`prepare.sh` 用 `OPENLAB_TOKEN` 里的只读 PAT 经 HTTPS 拉取（把该仓库的克隆地址重写为带 token 的形式，仅针对 `openairlab.git`）供 `feeds.sh` 克隆，未设置该 Secret 时准备阶段直接报错退出。功能说明、命令清单、页面布局与已知限制见独立仓库 README。

### 简路由 WiFi Manager（`wx-wireless` 软件包）

旧版 v3 文件覆盖（`files/common/www/wx`、CGI 代理、`/usr/libexec/rpcd/wx-wireless` 大 shell 脚本、`wifi-config.json`、`wx-permissions.sh`、cron `auto_switch`）已全部移除，也不再依赖外部 `wireless` 分发仓库。现在它与 OpenAirLab、wechatpush 等自定义插件一样，统一由 [feeds/custom.conf](feeds/custom.conf) 声明来源、分支和包映射，进入同一个 `custom` feed 管理：

```text
always|https://github.com/aguowork/VUE-OpenWrt-Wireless.git|main|release/wx-wireless:wx-wireless|npm ci --no-audit --no-fund && npm run package:openwrt
```

工作流程（全部由现有 `feeds.sh` 统一调度，无额外专用脚本）：

1. 每次构建对 `main` 分支做浅克隆拉取最新代码，并在 `sources.lock` 记录来源 URL、`main` 分支与实际 commit SHA。
2. 第 5 列可选「构建钩子」在复制进 feed 前于仓库根目录执行（runner 已由 `actions/setup-node` 提供 Node 22）：直接调用主仓公开固定的 `npm run package:openwrt` 入口（内部完成前端构建并输出到主仓约定的 `release/wx-wireless/` 目录，含 Makefile、前端产物、由后端自动派生的 ACL、ucode 后端、procd 服务、默认 UCI 配置与 `keep.d`）。下游无需硬编码主仓的模板路径或组装脚本参数；包修订号默认取主仓提交时间戳，每次新提交严格递增，方便单独装包时 `apk add --upgrade` 升级。
3. 钩子完成后 `feeds.sh` 走与其他自定义包完全一致的流程：校验 `Makefile` 存在、复制到 `custom/wx-wireless`、建立 `custom` feed 索引并由 `./scripts/feeds install` 安装；`configs/common.config` 中的 `CONFIG_PACKAGE_wx-wireless=y` 经 `make defconfig` 解析依赖，编译为当前上游原生格式（ImmortalWrt `openwrt-25.12` 为 `.apk`）直接内置进固件。
4. 发布整理时，`package.py` 同时把编译产出的独立 `wx-wireless-*.apk` 包文件放入 `dist/` 并计入 `SHA256SUMS`，方便同版本系统不刷机单独安装或升级。

## 定制边界

配置以**设备选择 + 公共插件 + 可选功能**合并，其余沿用上游 Kconfig 默认值，再由 `make defconfig` 解析依赖。本仓库维护三类叠加：

- 指定插件及其运行依赖；替换同名包的范围由 [feeds/custom.conf](feeds/custom.conf) 声明。该清单可选第 5 列「构建钩子」（命令内勿含 `|` 分隔符）：带钩子的仓库在复制进 `custom` feed 前使用完整浅克隆并在根目录执行钩子，适合需先编译前端/生成 Makefile 的仓库；不带钩子的原有行保持稀疏克隆与原逻辑不变。
- `files/` 中的脚本、UCI 配置和网页；现有无线、中继、防火墙及定时任务等行为继续生效。
- 统一 LAN 地址、root 默认密码、六项通用凭据及当前目标的热点预置 Secret；密码与凭据仅在构建临时树中生成。

框架对源码的改动限定在清单声明的插件包替换，以及生成 feed 索引前执行的三项已知打包兼容修正：

- Kong AdGuardHome 的 `PKG_VERSION` 若为 `1.8-20221120`，改为 `1.8.20221120`，使其可被 APK 接受；此写法也兼容 IPK。
- OAF 后端 `appfilter` 的已知安装规则将 ACL 文件安装为 `oaf.json`，避免与 LuCI 包的 `luci-app-oaf.json` 重名。两份 JSON 的权限组与内容均保留。
- 从 luci feed 集中到 `custom` feed 的 LuCI 包若写 `include ../../luci.mk`，改为 `include $(TOPDIR)/feeds/luci/luci.mk`，避免相对路径失效。

其余采用上游提供的 feeds、补丁、工具链、驱动等平台能力、主题、包管理器和系统版本信息。额外软件包是否预装由上游默认值和依赖决定。遇到上游与指定插件不兼容的问题时构建报错，由维护者调整来源版本。

文件按以下顺序覆盖，同路径文件以后者为准：

```text
上游已有 files → files/common → 当前目标文件目录 → 生成的登录与凭据文件
```

## 目录与维护

| 路径 | 用途 |
| --- | --- |
| [profiles/](profiles/) | 各构建目标的源码地址、分支、设备配置和文件目录 |
| [configs/devices/](configs/devices/) | 各设备的镜像选择 |
| [configs/common.config](configs/common.config) | 公共插件、中文、运行依赖及构建缓存与镜像元数据选项 |
| [configs/features/](configs/features/) | Passwall、daed 可选配置 |
| [configs/root-password.txt](configs/root-password.txt) | 固件默认 root 密码 |
| [feeds/custom.conf](feeds/custom.conf) | 指定插件来源、分支、包替换范围及可选构建钩子 |
| OpenAirLab（私有仓库 `aguowork/openairlab`） | 独立维护的无线实验工具：`mtk-zerokey`（命令行/PoC）与 `luci-app-zerokey`（LuCI 页面），由 `feeds/custom.conf` 引用 |
| [files/common/](files/common/) | 所有目标共用的文件 |
| [files/ax6immortalwrt_official/](files/ax6immortalwrt_official/) | AX6 文件覆盖 |
| [files/ax6000immortalwrt_official/](files/ax6000immortalwrt_official/) | AX6000 文件覆盖 |
| [.github/scripts/](.github/scripts/) | 源码准备、配置合并、文件与凭据生成、发布整理 |
| [.github/workflows/build.yml](.github/workflows/build.yml) | Actions 输入、编译、缓存和发布流程 |

**两个设备的设备配置和文件目录独立维护。** 即使当前内容相同，也可分别适配后续变化；明确通用的部分放入 `configs/common.config` 和 `files/common/`。

### 新增设备或上游

1. 在 `profiles/` 添加目标文件，填写 `SOURCE_URL`、`SOURCE_BRANCH`、`DEVICE_CONFIG` 和 `FILES_PROFILE`。
2. 在 `configs/devices/` 添加最小设备配置，在 `files/` 创建该目标需要的覆盖目录。
3. 在工作流的 `device` 选项中登记目标，运行构建并验证设备功能。

例如，AX6000 的 Profile 为：

```bash
SOURCE_URL=https://github.com/immortalwrt/immortalwrt.git
SOURCE_BRANCH=openwrt-25.12
DEVICE_CONFIG=redmi_ax6000_immortalwrt_official
FILES_PROFILE=ax6000immortalwrt_official
```

设备片段只保留必要选择，其余配置由 `make defconfig` 按上游 Kconfig 默认值解析，避免维护从旧固件复制的大量配置。发布目标路径由最终编译配置确定。

`openwrt/`、`.work/`、`dist/` 和 `__pycache__/` 均为本地生成目录，已由 Git 忽略；分别用于源码与编译、临时文件与日志、发布文件、Python 缓存，可按需清理，运行时会重新生成。

## 发布文件与排错

发布前自动检查设备选择、必需插件与依赖、已关闭的功能、固件镜像及校验和。首次启动、无线和插件的实际运行情况仍需在对应设备上验证。

| 文件 | 内容 |
| --- | --- |
| 固件镜像 | 当前目标输出的镜像 |
| `*.manifest` | 固件内的软件包及版本清单 |
| `profiles.json` | 设备镜像元数据 |
| `kmods-<构建目标>.tar.gz` | 本次构建的内核模块包，须与本次固件配套使用 |
| `wx-wireless-*.apk` | 本次构建编译出的简路由独立安装包（同版本系统可单独 `apk add --allow-untrusted` 安装/升级） |
| `required.config` | 本仓库要求的显式配置与功能开关 |
| `build.config` | `make defconfig` 解析后的实际配置 |
| `sources.lock` | 源码和 feeds 的实际提交 |
| `build-info.json` | 构建来源、内核和插件信息 |
| `*.buildinfo` | 上游生成的配置、软件源与版本记录（存在时一并保留） |
| `RELEASE.md` | 本次发布说明 |
| `SHA256SUMS` | 发布附件的 SHA256 校验和 |

在 Linux 等提供 `sha256sum` 的环境中，将附件下载到同一目录后执行：

```bash
sha256sum --check SHA256SUMS
```

排查问题时，对照 `required.config`、`build.config` 和 `*.manifest` 判断所需配置与软件包是否生效，再通过 `sources.lock` 定位本次使用的上游提交。

## 致谢与许可

项目基于 [ZqinKing/wrt_release](https://github.com/ZqinKing/wrt_release) 重构，感谢各固件上游和插件作者。

本仓库采用 [GPL-3.0](LICENSE)；上游源码和软件包遵循各自许可证。
