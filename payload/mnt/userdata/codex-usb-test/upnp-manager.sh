#!/bin/sh
PATH=/sbin:/bin:/usr/sbin:/usr/bin
export PATH
D=/mnt/userdata/codex-usb-test
mkdir /tmp/codex-upnp-control.lock 2>/dev/null || exit 0
trap 'rmdir /tmp/codex-upnp-control.lock 2>/dev/null' EXIT
stop_upnp() {
 pid=$(cat "$D/upnp.pid" 2>/dev/null)
 case "$pid" in ''|*[!0-9]*) ;; *)
  if kill -0 "$pid" 2>/dev/null && tr '\000' ' ' <"/proc/$pid/cmdline" | grep -q '/codex-usb-test/miniupnpd';then
   kill "$pid" 2>/dev/null || :
   for n in 1 2 3;do kill -0 "$pid" 2>/dev/null || break;sleep 1;done
  fi;;
 esac
 oldlan=$(cat "$D/upnp-lan" 2>/dev/null);oldwan=$(cat "$D/upnp-wan" 2>/dev/null)
 case "$oldwan" in sipa_eth[0-9])
  iptables -t nat -D PREROUTING -i "$oldwan" -j CDX_UPNP_NAT 2>/dev/null || :
  iptables -t nat -D POSTROUTING -o "$oldwan" -j CDX_UPNP_POST 2>/dev/null || :
  iptables -D FORWARD -i "$oldwan" -j CDX_UPNP_FWD 2>/dev/null || :;;
 esac
 iptables -D INPUT -p tcp --dport 52999 -j CDX_UPNP_IN 2>/dev/null || :
 iptables -D INPUT -p udp --dport 1900 -j CDX_UPNP_IN 2>/dev/null || :
 for chain in CDX_UPNP_FWD CDX_UPNP_IN;do iptables -F "$chain" 2>/dev/null || :;iptables -X "$chain" 2>/dev/null || :;done
 for chain in CDX_UPNP_NAT CDX_UPNP_POST;do iptables -t nat -F "$chain" 2>/dev/null || :;iptables -t nat -X "$chain" 2>/dev/null || :;done
 rm -f "$D/upnp.pid" "$D/upnp-signature" "$D/upnp-lan" "$D/upnp-wan"
}
if [ "${1:-}" = stop ] || [ ! -f "$D/upnp-enabled" ];then
 if [ -f "$D/upnp-lan" ] || [ -f "$D/upnp.pid" ];then stop_upnp;fi
 echo DISABLED >"$D/upnp-status";exit 0
fi
LAN=;NET=
for n in /sys/class/net/eth*;do
 [ -e "$n/device" ] || continue
 iface=${n##*/}
 if ip addr show dev "$iface" | grep -q '192.168.67.1/24';then LAN=$iface;NET=192.168.67.0/24;break;fi
 done
if [ -z "$LAN" ] && [ "$(cat /sys/class/udc/29100000.dwc3/state 2>/dev/null)" = configured ];then LAN=usb0;NET=192.168.66.0/24;fi
WAN=$(ip route show default | awk '$1=="default"{for(i=1;i<=NF;i++)if($i=="dev"){print $(i+1);exit}}')
case "$WAN" in sipa_eth[0-9]) ;; *) echo WAITING_WAN >"$D/upnp-status";exit 0;;esac
[ -n "$LAN" ] || { echo WAITING_LAN >"$D/upnp-status";exit 0; }
WANIP=$(ip addr show dev "$WAN" | awk '$1=="inet"{split($2,a,"/");print a[1];exit}')
[ -n "$WANIP" ] || { echo WAITING_WAN >"$D/upnp-status";exit 0; }
signature="$LAN|$WAN|$WANIP"
pid=$(cat "$D/upnp.pid" 2>/dev/null)
if [ "$signature" = "$(cat "$D/upnp-signature" 2>/dev/null)" ];then
 case "$pid" in ''|*[!0-9]*) ;; *)
  if kill -0 "$pid" 2>/dev/null && tr '\000' ' ' <"/proc/$pid/cmdline" | grep -q '/codex-usb-test/miniupnpd' && iptables -t nat -C PREROUTING -i "$WAN" -j CDX_UPNP_NAT 2>/dev/null && iptables -C FORWARD -i "$WAN" -j CDX_UPNP_FWD 2>/dev/null && iptables -C INPUT -p tcp --dport 52999 -j CDX_UPNP_IN 2>/dev/null;then echo RUNNING >"$D/upnp-status";exit 0;fi;;
 esac
fi
stop_upnp
echo "$LAN" >"$D/upnp-lan";echo "$WAN" >"$D/upnp-wan"
if ! iptables -t nat -N CDX_UPNP_NAT || ! iptables -t nat -N CDX_UPNP_POST || ! iptables -N CDX_UPNP_FWD || ! iptables -N CDX_UPNP_IN;then stop_upnp;echo RULES_ERROR >"$D/upnp-status";exit 1;fi
iptables -t nat -I PREROUTING 1 -i "$WAN" -j CDX_UPNP_NAT
iptables -t nat -I POSTROUTING 1 -o "$WAN" -j CDX_UPNP_POST
iptables -I FORWARD 1 -i "$WAN" -j CDX_UPNP_FWD
iptables -A CDX_UPNP_IN -i lo -j ACCEPT
iptables -A CDX_UPNP_IN -i "$LAN" -s "$NET" -j ACCEPT
iptables -A CDX_UPNP_IN -j DROP
iptables -I INPUT 1 -p tcp --dport 52999 -j CDX_UPNP_IN
iptables -I INPUT 1 -p udp --dport 1900 -j CDX_UPNP_IN
if [ ! -r "$D/upnp.uuid" ];then
 hex=$(/home/root/busybox-aarch64 od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
 printf '%s' "$hex" | sed 's/\(........\)\(....\)\(....\)\(....\)\(............\)/\1-\2-\3-\4-\5/' >"$D/upnp.uuid"
fi
cat >"$D/miniupnpd.conf" <<EOF
ext_ifname=$WAN
ext_allow_private_ipv4=yes
ext_perform_stun=no
listening_ip=$LAN
http_port=52999
enable_upnp=yes
enable_pcp_pmp=no
secure_mode=yes
upnp_forward_chain=CDX_UPNP_FWD
upnp_nat_chain=CDX_UPNP_NAT
upnp_nat_postrouting_chain=CDX_UPNP_POST
lease_file=$D/upnp.leases
friendly_name=LINK 5G Gateway
model_name=UDX710 Gateway
notify_interval=120
clean_ruleset_interval=600
uuid=$(cat "$D/upnp.uuid")
deny 7681-7681 0.0.0.0/0 0-65535
deny 8080-8080 0.0.0.0/0 0-65535
deny 9527-9528 0.0.0.0/0 0-65535
deny 9998-9999 0.0.0.0/0 0-65535
deny 51886-51888 0.0.0.0/0 0-65535
deny 52999-52999 0.0.0.0/0 0-65535
allow 1024-65535 $NET 1-65535
deny 0-65535 0.0.0.0/0 0-65535
EOF
nohup setsid "$D/miniupnpd" -f "$D/miniupnpd.conf" -P "$D/upnp.pid" </dev/null >"$D/upnp-start.log" 2>&1 &
for n in 1 2 3;do
 sleep 1;pid=$(cat "$D/upnp.pid" 2>/dev/null)
 case "$pid" in ''|*[!0-9]*) ;; *)
  if kill -0 "$pid" 2>/dev/null && tr '\000' ' ' <"/proc/$pid/cmdline" | grep -q '/codex-usb-test/miniupnpd';then echo "$signature" >"$D/upnp-signature";echo RUNNING >"$D/upnp-status";exit 0;fi;;
 esac
done
stop_upnp;echo START_ERROR >"$D/upnp-status";exit 1
