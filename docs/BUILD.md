# 从源码构建

环境：Ubuntu 22.04／WSL2，aarch64-linux-gnu GCC、binutils、make、gcc、python3、bison、flex、libssl-dev、libelf-dev、pkg-config、autoconf、automake、libtool；内核旧构建脚本需要 HOSTCFLAGS=-fcommon。重建与原二进制的字节级一致性不保证。

下载同一 Release 的 sources tar.gz 并解压到 `/var/tmp/link-public-build/sources/`，目录中应包含 5 个上游压缩包。先对照 Release SHA256SUMS 检查下载。

```sh
sudo apt-get install gcc-aarch64-linux-gnu binutils-aarch64-linux-gnu build-essential python3 bison flex libssl-dev libelf-dev pkg-config autoconf automake libtool
BUILD=/var/tmp/link-public-build sh scripts/build-userspace.sh
SOURCES=/var/tmp/link-public-build/sources BUILD=/var/tmp/link-module-build sh scripts/build-modules.sh
python3 scripts/package.py
```

`build-userspace.sh` 构建静态 musl 用户态，复用发行版 Linux UAPI 头文件；BSD queue.h 的完整版权声明随源码保留。dnsmasq 禁用 DBus／IDN／AUTH／TFTP／DNSSEC／Lua／inotify，作为 RA 与无状态 DHCPv6 服务，不作为通用 DNS 代理。MiniUPnPd 使用 libip4tc，未替换设备现有 iptables。

`build-modules.sh` 使用 upstream Linux 4.14.98 和本仓库重建配置，不是厂商完整 BSP。PINCTRL Kconfig 显式打开以匹配布局，VLAN_8021Q、NETWORK_SECMARK 也参与 net_device／skb 布局。不能仅凭 vermagic 判断兼容。ABI 自检本身也是内核模块，错误 ABI 上加载有风险，因此安装入口先检查已知 boot 指纹。

发行版附的五个 `.ko` 来自此前实机验证构建。若重新编译，请先在可恢复的测试设备验证，不要覆盖唯一在用设备上的模块。

本项目的 vendor Host API `extcon_find_edev_by_node` 并非 upstream 4.14.98 API，由设备内核导出。缺失符号、不同 ABI、不同设备树均应停止适配。

不包括厂家 boot、基带、NV、eSIM 或完整私人刷机包。源码包中的 upstream Linux 不是可直接刷入该设备的固件。
