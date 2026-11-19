#!/bin/sh
# Run after extracting the companion sources archive into $BUILD/sources.
set -eu
REPO=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
BUILD=${BUILD:-/var/tmp/link-public-build}
JOBS=${JOBS:-4}
CCGNU=${CCGNU:-aarch64-linux-gnu-gcc}
OUT="$REPO/runtime/mnt/userdata/codex-usb-test"
mkdir -p "$BUILD" "$OUT"
cd "$BUILD"
[ -d musl-1.2.5 ] || tar xf sources/musl-1.2.5.tar.gz
cd musl-1.2.5
CC="$CCGNU" AR=aarch64-linux-gnu-ar RANLIB=aarch64-linux-gnu-ranlib ./configure --prefix="$BUILD/musl" --target=aarch64-linux-musl --disable-shared
make -j"$JOBS" AR=aarch64-linux-gnu-ar RANLIB=aarch64-linux-gnu-ranlib
make install AR=aarch64-linux-gnu-ar RANLIB=aarch64-linux-gnu-ranlib
CC="$BUILD/musl/bin/musl-gcc"
export CC
# Kernel UAPI headers only: never mix glibc's libc headers into musl.
for n in linux asm asm-generic; do
 [ -e "$BUILD/musl/include/$n" ] || ln -s "/usr/aarch64-linux-gnu/include/$n" "$BUILD/musl/include/$n"
done
mkdir -p "$BUILD/musl/include/sys"
cp "$REPO/src/queue.h" "$BUILD/musl/include/sys/queue.h"
for n in usb-select-vendor cpe-dns pd-probe kmsg-recorder; do
 "$CC" -Os -static "$REPO/src/$n.c" -o "$OUT/$n"
done
cd "$BUILD"
[ -d dnsmasq-2.93 ] || tar xf sources/dnsmasq-2.93.tar.gz
cd dnsmasq-2.93
make clean
make -j"$JOBS" CC="$CC" CFLAGS='-Os' LDFLAGS='-static' COPTS='-DNO_DBUS -DNO_IDN -DNO_AUTH -DNO_TFTP -DNO_DNSSEC -DNO_LUASCRIPT -DNO_INOTIFY'
cp src/dnsmasq "$OUT/dnsmasq"
cd "$BUILD"
[ -d iptables-1.8.11 ] || tar xf sources/iptables-1.8.11.tar.xz
cd iptables-1.8.11
CC="$CC" ./configure --host=aarch64-linux-musl --disable-nftables --disable-shared --enable-static --disable-connlabel --disable-bpf-compiler --without-kernel CFLAGS=-Os
make -j"$JOBS" -C libiptc
cd "$BUILD"
[ -d miniupnp-miniupnpd_2_3_11 ] || tar xf sources/miniupnpd-2.3.11.tar.gz
cd miniupnp-miniupnpd_2_3_11/miniupnpd
PKG_CONFIG=/bin/false ./configure --firewall=iptables --leasefile --vendorcfg --strict --disable-pppconn --disable-tests --host-os=Linux --host-os-version=4.14.98 --host-machine=aarch64
sed -i 's/^#undef IPTABLES_143$/#define IPTABLES_143 1/' config.h
printf '\nCPPFLAGS += -I%s/iptables-1.8.11/include\nLDLIBS += %s/iptables-1.8.11/libiptc/.libs/libip4tc.a\n' "$BUILD" "$BUILD" >>config.mk
make -j"$JOBS" CC="$CC" CFLAGS='-Os -fno-strict-aliasing -Wall' LDFLAGS=-static
cp miniupnpd "$OUT/miniupnpd"
for n in usb-select-vendor cpe-dns pd-probe kmsg-recorder dnsmasq miniupnpd; do
 aarch64-linux-gnu-strip --strip-debug "$OUT/$n"
done
