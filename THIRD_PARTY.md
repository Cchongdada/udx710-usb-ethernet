# 第三方组件与分发边界

- Linux 4.14.98／mii／r8152 RTL8153 驱动：GPL-2.0。完整 upstream tar.xz 在 Release companion sources 中。自定义驱动代码、ABI 配置与模块构建脚本在 src/ 与 scripts/。原有 Linux 许可证见 licenses/Linux-GPL-2.0.txt。
- Realtek r8152 2.22.1 RTL8156 驱动：源文件声明 GPL；修改后的完整 r8152.c 与 compatibility.h 随仓库提供，保留原版权。只绑定 0bda:8156 vendor-class 接口，不抢 RTL8153。
- dnsmasq 2.93：本分发选择 GPL-2.0，见 licenses/dnsmasq-GPL-2.0.txt；完整源码包在 Release companion sources 中。
- MiniUPnPd 2.3.11：保留 licenses/MiniUPnPd.txt；与 GPL-2.0 的 libip4tc（iptables 1.8.11）静态链接，组合二进制按 GPL-2.0 分发。两个上游完整源码包均在 companion sources 中。
- musl 1.2.5：MIT 与源码中注明的其他许可，完整声明见 licenses/musl.txt，完整源码包在 companion sources 中。公开包用户态静态链接 musl，不分发原设备构建使用的静态 glibc 程序。
- BSD sys/queue.h：三条款 BSD，完整版权和声明见 licenses/BSD-queue.txt 与 src/queue.h。
- GCC 编译器运行库遵守 GCC Runtime Library Exception；编译工具本身不随安装包分发。
- Python websocket-client 1.9.0：Apache-2.0，安装器通过 pip 获取，不将依赖代码复制入仓库。

Kirito／爱点赞原后台二进制、原 index.js、Layui、原厂固件、刷机 EXE 均不在本仓库和 Release 中。安装时从使用者已拥有的设备复制原 index.js 为本机 legacy.js，不替这些组件重新授予许可证。

本项目新增代码 GPL-2.0-only。对于上游文件，其原始声明优先。界面保留 By Kirito & 爱点赞 署名；截图明确为示例数据设计稿。

## 对应源码

安装 ZIP 与源码 companion 必须在同一个公开 Release 提供，并分别校验 SHA-256。companion 只含公开上游源码，不含任何设备备份。src/ 和 scripts/ 的归档版本随安装 ZIP 提供，可以在相同 release tag 查看。

上游来源：

- https://cdn.kernel.org/pub/linux/kernel/v4.x/linux-4.14.98.tar.xz
- https://deb.debian.org/debian/pool/main/d/dnsmasq/dnsmasq_2.93.orig.tar.gz
- https://github.com/miniupnp/miniupnp/tree/miniupnpd_2_3_11
- https://deb.debian.org/debian/pool/main/i/iptables/iptables_1.8.11.orig.tar.xz
- https://musl.libc.org/releases/musl-1.2.5.tar.gz
