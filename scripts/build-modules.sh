#!/bin/sh
set -eu
REPO=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
BUILD=${BUILD:-/var/tmp/link-module-build}
JOBS=${JOBS:-4}
mkdir -p "$BUILD"
cd "$BUILD"
[ -d linux-4.14.98 ] || tar xf "${SOURCES:?set SOURCES to companion archive directory}/linux-4.14.98.tar.xz"
K="$BUILD/linux-4.14.98"
O="$BUILD/kernel-out"
mkdir -p "$O" "$BUILD/modules"
cp "$REPO/src/kernel.config" "$O/.config"
python3 - "$K" <<'PY'
from pathlib import Path
import sys
p=Path(sys.argv[1])/'drivers/pinctrl/Kconfig'
s=p.read_text();s=s.replace('config PINCTRL\n\tbool\n','config PINCTRL\n\tbool "Pin control core (UDX710 ABI reconstruction)"\n',1);p.write_text(s)
PY
make -C "$K" O="$O" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- HOSTCFLAGS=-fcommon olddefconfig modules_prepare
cp "$REPO/src/abi_selftest.c" "$REPO/src/udx710_host_probe.c" "$REPO/src/Makefile" "$BUILD/modules/"
FLAGS='-fno-pic -fno-pie -Wno-error=array-bounds'
make -C "$K" O="$O" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- KCFLAGS="$FLAGS" M="$BUILD/modules" modules
for n in rtl8153 rtl8156; do
 mkdir -p "$BUILD/$n"
 cp "$REPO/src/$n/"* "$BUILD/$n/"
 make -C "$K" O="$O" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- KCFLAGS="$FLAGS" M="$BUILD/$n" modules
done
make -C "$K" O="$O" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- KCFLAGS="$FLAGS" M=drivers/net mii.ko
OUT="$REPO/runtime/mnt/userdata/codex-usb-test"
mkdir -p "$OUT"
for n in abi_selftest udx710_host_probe; do aarch64-linux-gnu-strip --strip-debug "$BUILD/modules/$n.ko" -o "$OUT/$n.ko";done
aarch64-linux-gnu-strip --strip-debug "$O/drivers/net/mii.ko" -o "$OUT/mii.ko"
aarch64-linux-gnu-strip --strip-debug "$BUILD/rtl8153/r8152.ko" -o "$OUT/r8152-rtl8153-noreset.ko"
aarch64-linux-gnu-strip --strip-debug "$BUILD/rtl8156/r8152.ko" -o "$OUT/r8152-rtl8156-dual.ko"
echo 'Rebuilt modules require real-device validation. Do not assume matching uname proves ABI compatibility.'
