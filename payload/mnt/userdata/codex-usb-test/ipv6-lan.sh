#!/bin/sh
PATH=/sbin:/bin:/usr/sbin:/usr/bin
export PATH
D=/mnt/userdata/codex-usb-test
stop_ipv6() {
 old=$(cat "$D/ipv6-prefix" 2>/dev/null);oldwan=$(cat "$D/ipv6-wan" 2>/dev/null)
 pid=$(cat "$D/ipv6.pid" 2>/dev/null)
 case "$pid" in ''|*[!0-9]*) ;; *)
  if kill -0 "$pid" 2>/dev/null && tr '\000' ' ' <"/proc/$pid/cmdline" | grep -q 'dnsmasq.*ipv6-lan.conf';then kill "$pid";fi;;
 esac
 oldlan=${old##*:};oldprefix=${old%:*}
 case "$oldwan:$oldlan" in sipa_eth[0-9]:eth[0-9])
  ip -6 rule del pref 410 iif "$oldwan" to "$oldprefix::/64" lookup 167 2>/dev/null || :
  ip -6 rule del pref 412 from "$oldprefix::/64" lookup 167 2>/dev/null || :
  ip -6 rule del pref 411 iif "$oldlan" lookup 167 2>/dev/null || :
  ip -6 route del "$oldprefix::/64" dev "$oldlan" table 167 2>/dev/null || :
  ip -6 route del default dev "$oldwan" table 167 2>/dev/null || :
  ip -6 route del "$oldprefix::/64" dev "$oldlan" metric 128 2>/dev/null || :
  ip -6 addr del "$oldprefix::1/64" dev "$oldlan" 2>/dev/null || :;;
 esac
 rm -f "$D/ipv6-prefix" "$D/ipv6-wan" "$D/ipv6.pid"
}
if [ "${1:-}" = stop ];then stop_ipv6;exit 0;fi
LAN=${1:-eth0};WAN=${2:-sipa_eth0}
case "$LAN:$WAN" in eth[0-9]:sipa_eth[0-9]) ;; *) exit 1;;esac
[ -e "/sys/class/net/$LAN/device" ] || exit 0
raw=$(awk -v w="$WAN" '$6==w && $3=="40" && $4=="00" {print $1;exit}' /proc/net/if_inet6)
[ ${#raw} = 32 ] || exit 0
prefix=$(printf '%.16s' "$raw" | sed 's/\(....\)\(....\)\(....\)\(....\)/\1:\2:\3:\4/')
old=$(cat "$D/ipv6-prefix" 2>/dev/null)
oldwan=$(cat "$D/ipv6-wan" 2>/dev/null)
if [ -n "$old" ] && { [ "$old" != "$prefix:$LAN" ] || [ "$oldwan" != "$WAN" ]; };then stop_ipv6;fi
ip -6 route replace "$prefix::/64" dev "$LAN" table 167 || exit 1
ip -6 route replace default dev "$WAN" table 167 || exit 1
ip -6 rule | grep -q "^410:.*iif $WAN.*lookup 167" || ip -6 rule add pref 410 iif "$WAN" to "$prefix::/64" lookup 167 || exit 1
ip -6 rule | grep -q "^411:.*iif $LAN.*lookup 167" || ip -6 rule add pref 411 iif "$LAN" lookup 167 || exit 1
ip -6 rule | grep -q "^412:.*lookup 167" || ip -6 rule add pref 412 from "$prefix::/64" lookup 167 || exit 1
pid=$(cat "$D/ipv6.pid" 2>/dev/null)
if [ "$old" = "$prefix:$LAN" ];then
 case "$pid" in ''|*[!0-9]*) ;; *) kill -0 "$pid" 2>/dev/null && tr '\000' ' ' <"/proc/$pid/cmdline" | grep -q 'dnsmasq.*ipv6-lan.conf' && exit 0;;esac
fi
echo 1 >/proc/sys/net/ipv6/conf/all/forwarding
echo 2 >"/proc/sys/net/ipv6/conf/$WAN/accept_ra"
echo 0 >"/proc/sys/net/ipv6/conf/$LAN/accept_ra"
if ! ip -6 addr show dev "$LAN" | grep -q "$prefix::1/64";then
 ip -6 addr add "$prefix::1/64" dev "$LAN" || exit 1
fi
ip -6 route replace "$prefix::/64" dev "$LAN" metric 128 || exit 1
dns=$(dbus-send --system --print-reply --dest=org.ofono /ril_0 org.ofono.ConnectionManager.GetContexts 2>/dev/null | awk '/string "DomainNameServers"/{d=1;next} d&&/\]/{d=0} d&&/string "/{gsub(/"/,"",$2);if($2 ~ /:/ && $2 !~ /[^0-9a-fA-F:]/)print $2}' | sort -u)
[ ! -r "$D/dns-current6" ] || dns=$(cat "$D/dns-current6")
dnsline=
for ns in $dns;do dnsline="$dnsline,[$ns]";done
if [ -z "$dnsline" ];then
 for ns in 2408:8888:0:8888::8 2408:8899:0:8899::8;do
  ip -6 route show | grep -q "$ns.*dev $WAN" && dnsline="$dnsline,[$ns]"
 done
fi
cat >"$D/ipv6-lan.conf" <<EOF
port=0
interface=$LAN
bind-interfaces
user=
group=
enable-ra
dhcp-range=$prefix::,ra-stateless,64,600s
ra-param=$LAN,mtu:1500,10,90
dhcp-leasefile=$D/ipv6.leases
pid-file=$D/ipv6-daemon.pid
log-facility=-
EOF
printf 'dhcp-option=option6:dns-server%s\n' "$dnsline" >>"$D/ipv6-lan.conf"
"$D/dnsmasq" --test -C "$D/ipv6-lan.conf" || exit 1
nohup setsid "$D/dnsmasq" -k -C "$D/ipv6-lan.conf" </dev/null >"$D/ipv6.log" 2>&1 &
echo $! >"$D/ipv6.pid"
echo "$prefix:$LAN" >"$D/ipv6-prefix"
echo "$WAN" >"$D/ipv6-wan"
echo IPV6_ROUTER_ADVERTISEMENT_STARTED
