#!/bin/sh
PATH=/sbin:/bin:/usr/sbin:/usr/bin
export PATH
D=/mnt/userdata/codex-usb-test
if ! mkdir "$D/dns-policy.lock" 2>/dev/null;then
 pid=$(cat "$D/dns-policy.pid" 2>/dev/null)
 case "$pid" in ''|*[!0-9]*) ;; *) if [ "$pid" != "$$" ] && kill -0 "$pid" 2>/dev/null && tr '\000' ' ' <"/proc/$pid/cmdline" | grep -q 'dns-policy.sh';then exit 0;fi;;esac
 rmdir "$D/dns-policy.lock" 2>/dev/null || exit 0
 mkdir "$D/dns-policy.lock" 2>/dev/null || exit 0
fi
echo $$ >"$D/dns-policy.pid"
trap 'rm -f "$D/dns-policy.pid";rmdir "$D/dns-policy.lock" 2>/dev/null' EXIT
mode=$(cat "$D/dns-mode" 2>/dev/null)
case "$mode" in ali|tencent|auto) ;; *) mode=auto;;esac
case "$mode" in
 ali) dns4='223.5.5.5 223.6.6.6';dns6='2400:3200::1 2400:3200:baba::1';;
 tencent) dns4='119.29.29.29';dns6='2402:4e00:: 2402:4e00:1::';;
 auto)
  list=$(dbus-send --system --print-reply --reply-timeout=2000 --dest=org.ofono /ril_0 org.ofono.ConnectionManager.GetContexts 2>/dev/null | awk '/string "DomainNameServers"/{d=1;next} d&&/\]/{d=0} d&&/string "/{gsub(/"/,"",$2);if($2 !~ /[^0-9a-fA-F:.]/)print $2}' | sort -u)
  dns4=$(printf '%s\n' "$list" | awk '/^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/' | tr '\n' ' ')
  dns6=$(printf '%s\n' "$list" | awk '/:/ && !/\./' | tr '\n' ' ')
  [ -n "$dns4" ] || dns4=$(tr '\r\n' '  ' <"$D/carrier-dns.txt")
  preferred=$(tr -d '\r\n' <"$D/preferred-dns.txt" 2>/dev/null)
  ordered=;found=0
  for ns in $dns4;do if [ "$ns" = "$preferred" ];then found=1;else ordered="$ordered $ns";fi;done
  [ "$found" != 1 ] || dns4="$preferred$ordered";;
esac
dns4=$(printf '%s\n' "$dns4" | awk '{$1=$1;print}')
dns6=$(printf '%s\n' "$dns6" | awk '{$1=$1;print}')
old4=$(cat "$D/dns-current4" 2>/dev/null);old6=$(cat "$D/dns-current6" 2>/dev/null)
if [ "$old4" != "$dns4" ] || [ "$old6" != "$dns6" ];then
 printf '%s\n' "$dns4" >"$D/dns-current4.new";mv "$D/dns-current4.new" "$D/dns-current4"
 printf '%s\n' "$dns6" >"$D/dns-current6.new";mv "$D/dns-current6.new" "$D/dns-current6"
 touch "$D/dns-reload-request"
fi
# Use ConnMan's own per-service API; do not overwrite its generated resolv.conf.
service=$(dbus-send --system --print-reply --reply-timeout=2000 --dest=net.connman / net.connman.Manager.GetServices 2>/dev/null | awk '/object path "/{p=$3;gsub(/"/,"",p);sub(/^.*\//,"",p);cell=(p~/^cellular_/)} /string "State"/{state=1;next} state&&/variant.*string /{v=$3;gsub(/"/,"",v);if(cell&&(v=="ready"||v=="online")){print p;exit}state=0}')
if [ -n "$service" ];then
 sig="$mode|$service|$dns4|$dns6"
 if [ "$(cat "$D/dns-system-signature" 2>/dev/null)" != "$sig" ];then
  /home/root/busybox-aarch64 timeout 5 connmanctl config "$service" --nameservers $dns4 $dns6 >"$D/dns-system.log" 2>&1
  rc=$?
  if [ "$rc" = 0 ] && ! grep -q '^Error' "$D/dns-system.log";then printf '%s' "$sig" >"$D/dns-system-signature";fi
 fi
fi
