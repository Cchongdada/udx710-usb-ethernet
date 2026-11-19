#!/bin/sh
PATH=/sbin:/bin:/usr/sbin:/usr/bin
export PATH
D=/mnt/userdata/codex-usb-test
[ -f "$D/enabled" ] || exit 0
mkdir /tmp/codex-cpe-start.lock 2>/dev/null || exit 0
sleep 30
state=$(cat /sys/class/udc/29100000.dwc3/state 2>/dev/null)
if [ "$state" = configured ];then
 echo USB_PC_MODE > "$D/state"
 rmdir /tmp/codex-cpe-start.lock 2>/dev/null || :
 exit 0
fi
[ ! -f "$D/latest.log" ] || cp "$D/latest.log" "$D/latest.previous.log"
echo "$$" > "$D/service.pid"
CPE_AUTO=1
export CPE_AUTO
exec sh "$D/capture.sh"
