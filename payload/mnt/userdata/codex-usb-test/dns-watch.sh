#!/bin/sh
PATH=/sbin:/bin:/usr/sbin:/usr/bin
export PATH
D=/mnt/userdata/codex-usb-test
if [ -r "$D/dns-watch.pid" ];then
 oldpid=$(cat "$D/dns-watch.pid")
 case "$oldpid" in ''|*[!0-9]*) ;; *)
  if [ "$oldpid" != "$$" ] && kill -0 "$oldpid" 2>/dev/null && tr '\000' ' ' <"/proc/$oldpid/cmdline" | grep -q 'dns-watch.sh';then exit 0;fi;;
 esac
fi
echo $$ >"$D/dns-watch.pid"
rm -f "$D/dns-system-signature"
while :;do
 sh "$D/dns-policy.sh"
 sleep 30
done
