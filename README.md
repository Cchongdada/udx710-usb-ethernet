# UDX710 USB 网口共享与 LINK 白色后台

将特定版本的 Soyealink／华为 5G 通信壳切换为 USB Host，连接 RTL8153／RTL8156 网卡，共享蜂窝 IPv4 和原生 IPv6，并提供白色管理后台。

**这是特定固件的增量适配项目，不是通用刷机包。不会刷写 boot、基带或设备固件，也不包含原厂固件、破解包、eSIM 配置。**

![白色后台设计稿，示例数据](docs/images/dashboard.png)

## 适合谁使用

适合已有对应设备与兼容后台、希望增加有线网络共享及集中管理界面的使用者。普通手机、其他通信壳或仅使用相同芯片的设备，不能据此判断兼容。

项目由设备适配模块、网络管理脚本、Web 管理页面和部署/恢复工具组成；复用设备已有服务，不替代完整固件。

## 从哪里开始

1. 先核对下面的硬件、内核、固件指纹及已有服务。
2. 使用 [Releases](https://github.com/Cchongdada/udx710-usb-ethernet/releases) 的安装包，按“Windows 一键安装”操作。
3. 按“接线与访问”连接，检查 IPv4/IPv6 的实际联网结果。
4. 故障处理参见“备份与恢复”；自行编译参见 [构建说明](docs/BUILD.md)。
5. 已验证范围参见 [验证说明](docs/VALIDATION.md)，组件来源参见 [THIRD_PARTY.md](THIRD_PARTY.md)。

## 先看兼容范围

- 实测硬件：改装 Soyealink SY108-658，UDX710／aarch64。
- 实测内核：Linux `4.14.98`，构建时间 `Sun Aug 21 08:15:09 UTC 2022`。
- 依赖：设备已有 Kirito 兼容后台 `9527`、无密码 root 网页终端 `7681`、BusyBox `/home/root/busybox-aarch64`、ofono／ConnMan、iptables、udhcpd。
- 已验证网卡 USB ID：`0bda:8153` 与 `0bda:8156`，按型号自动选择两个不同的驱动。
- 安装器还会核对**完整 boot 镜像 SHA-256**。仅内核版本相同不算兼容；指纹不匹配会停止，没有强制绕过选项。
- 其他 P50／P60／Mate50 型号、其他 Kirito 版本或相同芯片的其他设备：**没有验证，不应直接加载本项目模块**。

实测 boot 指纹：

```text
0280331b38ab3f7ca65173f7aeec738a4bd1e78b7498a720f9209814059c57c1
```

这是兼容性标识；仓库不提供该固件镜像。

## Windows 一键安装

1. 从 [Releases](https://github.com/Cchongdada/udx710-usb-ethernet/releases) 下载 `udx710-usb-ethernet-v1.0.0.zip`，**不要下载 GitHub 自动生成的 Source code ZIP**。后者不包含运行文件。
2. 安装 Python 3.10 或更新版本，确保 `py -3` 可用；解压安装包。
3. 先用已知正常的 USB 数据口连接电脑，确认能打开 `http://192.168.66.1:7681/`。安装期间不要另接第二路电源；关闭影响本地网段的 VPN／代理。
4. 双击 `Install-Windows.cmd`。脚本建立本地虚拟环境、安装固定版本 websocket-client，检查设备、上传校验文件，并自动备份旧文件。
5. 看到 `INSTALL_OK_REBOOT_MANUALLY` 后，按下文接线并手动断电重启。**脚本不会替你切换 Host 或重启**，避免上传中断。

已有网口连接时，在终端运行：

```powershell
.\Install-Windows.cmd --host 192.168.67.1
```

Linux／macOS 或手动运行：

```sh
python3 -m venv .venv
. .venv/bin/activate
pip install -r requirements.txt
python install.py --host 192.168.66.1 --check
python install.py --host 192.168.66.1 --install
```

不带动作参数默认为只读检查。固件指纹、依赖或校验不通过时请停止，不要改脚本跳过检查。

安装仅更新 `/mnt/userdata/codex-usb-test/`、四个首页文件以及两个开机 hook。设备原来的 `index.js`、Layui 和后台二进制留在原处；`legacy.js` 在本机从原 `index.js` 派生，仓库不重新分发原作者脚本。

**重装现有项目时保留原连接模式、DNS 和 UPnP 开关；首次安装启用自动网口，DNS 为运营商自动，UPnP 默认关闭。** 不复制作者设备的 DNS 缓存、网卡测试标记、租约、令牌或运营商标识。

## 接线与访问

本项目设备曾实测以下组合：

```text
电脑 USB 供电 ── 通信壳的 2.0 口
                    通信壳另一个口 ── RTL8153 ── 网线 ── 电脑网口
```

这次 RTL8153 在 USB 上协商到 **5000Mbps（SuperSpeed）**，网线侧 1000Mbps，IPv4／IPv6 DNS 和 HTTPS 均通过。**5000Mbps 是 USB 链路速度，不是实测网络吞吐量。**

已有实测记录包含另一个口单独接电脑时反复重启的现象，原因未确定，不应把该接口视为已验证的供电输入。上述双口组合只验证过 2.0 口由电脑供电；改接独立充电器的冷启动与长期稳定性未验证。不同改装板不能仅凭“2.0／3.0”标识推断供电接线。

此前也验证过单路外部供电与分线器的接法；双口方案和分线器方案不要混合成两路输入。项目不能从软件证明供电隔离，勿向未知相连的 VBUS 同时输入电源。

- USB Device 直连电脑：电脑获得 `192.168.66.x` 时，访问 `http://192.168.66.1:9527/`。
- USB Host＋网卡：电脑自动获得 `192.168.67.100–110`，访问 `http://192.168.67.1:9527/`。
- 两个地址对应同一套页面和配置。是否可达取决于当前连接方式与路由，不保证同时可达。
- 开机先等待约 30 秒。若已和电脑建立 USB Device 连接，保持 USB 管理；否则尝试 Host 和网口共享。
- 用后台“网口与双栈”保存 USB／自动网口模式，设置在下次开机生效。
- 用 CDC-ECM／CDC-NCM／RNDIS 页面改的是 USB Device 网卡协议，不是 Host 开关。

## 后台有什么

17 个功能入口：网络概况、网口与双栈、DNS 与地址、局域网设备、UPnP、流量、短信、短信转发、系统与重启、USB 协议、联网诊断、维护与备份、蜂窝参数、AT 控制台、ShellCrash、Clash 和网页终端。

白色紧凑布局，支持手机导航、功能搜索、网卡/USB 协商速率、IPv4/IPv6 分项诊断、服务健康、最近事件、配置导出与恢复。设备列表来自最近 ARP 邻居，不是强在线状态检测。配置导出只包含连接模式和 DNS，不含 UPnP 或 SIM 配置。

原后台 API 和嵌入工具仍由设备现有服务提供；本项目没有重新实现它们，嵌入工具内部界面沿用原样。截图是标注示例数据的设计稿，不代表每个功能在所有固件都可用。

### DNS

运营商自动／阿里／腾讯三种策略，同时维护 IPv4 和 IPv6 DNS。原设备三种策略均通过真实网口 DNS 查询。使用 ConnMan 的服务配置接口，不覆盖系统生成的 resolv.conf。终端需要 DHCP 续租或重新连接才能取得新下发值。

### IPv6、GUA 与 PD

GUA 来自运营商蜂窝会话。当前通过 RA/SLAAC＋无状态 DHCPv6 将蜂窝原生 `/64` 延伸到 LAN，没有 NAT66，**没有提供下游 DHCPv6-PD 服务**。

“检测上游 PD 能力”只发送 DHCPv6 SOLICIT，不发 REQUEST、不取得租约、不改现有地址或路由。原设备结果为未收到 PD 应答；不等于运营商永久不支持 PD。

直连终端已验证双栈。接另一台路由器 WAN 后，该路由器再向其 LAN 分发 IPv6，需要支持相应 IPv6 透传／中继或其他已验证方案，不能把 `/64` 共享当成独立 PD。两侧 IPv4 子网也不能冲突。

### UPnP

IPv4 IGD，默认关闭，支持开关、状态与映射列表。原设备已通过 SSDP 发现、创建、查询和删除临时映射；测试映射已清理。

开启 secure_mode：客户端只能映射自身内网地址，外部端口为 1024–65535，并保留管理端口。NAT-PMP、PCP、IPv6 pinhole 不随开关启用。

原设备蜂窝上游为 `10.x` 私网。**UPnP 只能控制通信壳本层 NAT，不能打通运营商 CGNAT，也不保证公网端口可达。** ALG 显示原内核实际状态，不改变原设置；未增加跨网段 IGMP/MLD 代理，IPv6 必要多播保留。

## 备份与恢复

每次安装先把将被覆盖的旧文件备份到设备本地 `/mnt/userdata/link-cpe-backups/<时间-随机编号>/`，目录仅 root 可访问。备份不上传 GitHub。

```sh
python install.py --host 192.168.66.1 --restore
# 如果当前通过网口连接，使用 --host 192.168.67.1
```

恢复只还原最近一次归档安装前的文件，并要求手动重启；不会在正在联网时强行卸载内核模块。**安装前已有本项目时，恢复回的是安装前的项目版本，不等于恢复厂商出厂固件。**

无法连接时，先移除网卡、用已知正常的数据口直连电脑后再上电，等待自动模式保留 USB 管理。此方法依赖设备能够正常建立 USB Device 连接，不是所有硬件故障的恢复保证。不要为恢复本项目刷写其他机型固件。

## 发布包与验证边界

项目测试设备的两张网卡分别通过断电换卡与重启后的 IPv4/IPv6 测试；未完成保持供电热换卡的实测。USB 3.0 双口接法实测使用 RTL8153；未在该接法下复测 RTL8156 的 SuperSpeed 和长期稳定性。

**v1.0.0 归档新增的通用安装器做过隔离环境测试，尚未在第二台真实设备上安装。** 驱动模块沿用本项目实机验证的二进制；公开包用户态程序从相同上游版本改为静态 musl 构建，附完整上游源码包和构建脚本，不与原设备的静态 glibc 二进制混淆。公开包构建验证结果见 Release 与 [验证说明](docs/VALIDATION.md)。公开包的重新构建用户态组合尚未完成真实设备回归。

GitHub Actions 检查 Python 测试、shell 语法和前端 JS 语法；不把模拟测试当成实际 5G、DHCP 或双栈联网证明。

## 源码、构建与贡献

- `payload/`：设备脚本、白色页面和 CGI。
- `src/`：Host 模块、ABI 自检、两版驱动和用户态辅助工具。
- `scripts/`：构建、打包、部署事务与恢复脚本。
- `runtime/`：本地／Release 才包含的预编译文件，Git 不跟踪。
- `docs/`：架构、验证、限制和界面设计稿。

完整上游源码在同一 Release 的 `udx710-usb-ethernet-sources-v1.0.0.tar.gz` 中，包含 Linux 4.14.98、dnsmasq 2.93、MiniUPnPd 2.3.11、iptables 1.8.11、musl 1.2.5。自定义源文件和配置在 Git 仓库及安装 ZIP 中。具体步骤见 [构建说明](docs/BUILD.md)。

新增设备适配应提供固件指纹、ABI 验证和实际联网结果，不能只在兼容清单里添加 uname 字符串。提 Issue 时请删除 IMEI、ICCID、IMSI、电话号码、短信、令牌和完整运营商 DBus 输出。

## 许可证与致谢

本项目自编代码使用 GPL-2.0-only；上游代码保留各自许可证，详见 [THIRD_PARTY.md](THIRD_PARTY.md)。原后台归 Kirito、爱点赞等原作者所有，本项目保留署名，不附带或重新许可他们的后台二进制、原始 JS、固件、Layui 或刷机 EXE。与 Huawei、Soyealink、Realtek 没有官方关联。
