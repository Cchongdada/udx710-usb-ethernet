#!/bin/sh
PATH=/sbin:/bin:/usr/sbin:/usr/bin
export PATH
D=/mnt/userdata/codex-usb-test
P=$D/panel
if [ -f "$D/upnp-enabled" ] && [ -r "$D/upnp-watch.sh" ];then
 nohup setsid sh "$D/upnp-watch.sh" </dev/null >"$D/upnp-watch.log" 2>&1 &
fi
if [ -r "$D/dns-watch.sh" ];then
 nohup setsid sh "$D/dns-watch.sh" </dev/null >"$D/dns-watch.log" 2>&1 &
fi
if [ -r "$D/panel.pid" ];then
 pid=$(cat "$D/panel.pid")
 case "$pid" in ''|*[!0-9]*) ;; *)
  if kill -0 "$pid" 2>/dev/null && tr '\000' ' ' <"/proc/$pid/cmdline" | grep -q 'httpd.*9528';then exit 0;fi;;
 esac
fi
/home/root/busybox-aarch64 od -An -N24 -tx1 /dev/urandom | tr -d ' \n' >"$D/panel-token"
chmod 600 "$D/panel-token"
rmdir "$D/panel.lock" 2>/dev/null || :
nohup setsid /home/root/busybox-aarch64 httpd -f -p 9528 -h "$P" -c "$P/httpd.conf" </dev/null >"$D/panel-http.log" 2>&1 &
echo $! >"$D/panel.pid"
