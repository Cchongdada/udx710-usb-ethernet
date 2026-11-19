#!/bin/sh
PATH=/sbin:/bin:/usr/sbin:/usr/bin
export PATH
D=/mnt/userdata/codex-usb-test
oldpid=$(cat "$D/upnp-watch.pid" 2>/dev/null)
case "$oldpid" in ''|*[!0-9]*) ;; *)
 if [ "$oldpid" != "$$" ] && kill -0 "$oldpid" 2>/dev/null && tr '\000' ' ' <"/proc/$oldpid/cmdline" | grep -q 'upnp-watch.sh';then exit 0;fi;;
esac
echo $$ >"$D/upnp-watch.pid"
while [ -f "$D/upnp-enabled" ];do sh "$D/upnp-manager.sh";sleep 5;done
sh "$D/upnp-manager.sh" stop
rm -f "$D/upnp-watch.pid"
