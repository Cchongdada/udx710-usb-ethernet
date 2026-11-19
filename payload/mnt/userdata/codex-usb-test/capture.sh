#!/bin/sh
set -u
D=/mnt/userdata/codex-usb-test
LAN_IF=; WAN_IF=; DHCP_PID=; KMSG_PID=; NAT_CREATED=0; FWD_CREATED=0; CONFIRMED=0
OLD_FORWARD=$(cat /proc/sys/net/ipv4/ip_forward)
remove_rules() {
 if [ "$NAT_CREATED" = 1 ]; then
  iptables -t nat -D POSTROUTING -s 192.168.67.0/24 -j CDX_CPE_NAT 2>/dev/null || :
  iptables -t nat -F CDX_CPE_NAT 2>/dev/null || :
  iptables -t nat -X CDX_CPE_NAT 2>/dev/null || :
  NAT_CREATED=0
 fi
 if [ "$FWD_CREATED" = 1 ]; then
  iptables -D FORWARD -i "$LAN_IF" -j CDX_CPE_FWD 2>/dev/null || :
  iptables -D FORWARD -o "$LAN_IF" -j CDX_CPE_FWD 2>/dev/null || :
  iptables -F CDX_CPE_FWD 2>/dev/null || :
  iptables -X CDX_CPE_FWD 2>/dev/null || :
  FWD_CREATED=0
 fi
}
cleanup() {
 [ ! -r "$D/ipv6-lan.sh" ] || sh "$D/ipv6-lan.sh" stop || :
 [ -z "$DHCP_PID" ] || kill "$DHCP_PID" 2>/dev/null || :
 [ -z "$KMSG_PID" ] || kill "$KMSG_PID" 2>/dev/null || :
 remove_rules
 [ -z "$LAN_IF" ] || ip addr del 192.168.67.1/24 dev "$LAN_IF" 2>/dev/null || :
 [ "$OLD_FORWARD" = 1 ] || echo "$OLD_FORWARD" >/proc/sys/net/ipv4/ip_forward
}
trap cleanup EXIT
get_dns() {
 dbus-send --system --print-reply --dest=org.ofono /ril_0 org.ofono.ConnectionManager.GetContexts 2>/dev/null | awk '/string "DomainNameServers"/{in_dns=1;next} in_dns&&/\]/{in_dns=0} in_dns&&/string "/{gsub(/"/,"",$2);if($2 ~ /^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/)print $2}'
}
start_dhcp() {
 [ ! -r "$D/dns-policy.sh" ] || sh "$D/dns-policy.sh"
 dns=$(get_dns | sort -u | tr '\n' ' ')
 [ -n "$dns" ] || dns=$(tr "\r\n" "  " < "$D/carrier-dns.txt")
 if [ -r "$D/preferred-dns.txt" ];then
  preferred=$(tr -d "\r\n" < "$D/preferred-dns.txt")
  ordered=;found=0
  for ns in $dns;do
   if [ "$ns" = "$preferred" ];then found=1;else ordered="$ordered $ns";fi
  done
  [ "$found" != 1 ] || dns="$preferred$ordered"
 fi
 [ ! -r "$D/dns-current4" ] || dns=$(cat "$D/dns-current4")
 cat > "$D/lan.conf" <<EOF
start 192.168.67.100
end 192.168.67.110
interface $LAN_IF
option subnet 255.255.255.0
option router 192.168.67.1
option dns $dns
option lease 600
auto_time 5
lease_file $D/nic.leases
pidfile $D/nic-udhcpd.pid
EOF
 : > "$D/nic.leases"
 udhcpd -f "$D/lan.conf" > "$D/dhcp.log" 2>&1 &
 DHCP_PID=$!
 echo "$DHCP_PID" > "$D/nic-managed.pid"
 echo "DHCP_STARTED iface=$LAN_IF dns=$dns"
}
start_forwarding() {
 iptables -t nat -N CDX_CPE_NAT || return 1
 NAT_CREATED=1
 if ! iptables -t nat -A CDX_CPE_NAT -o "$WAN_IF" -j MASQUERADE || ! iptables -t nat -I POSTROUTING 1 -s 192.168.67.0/24 -j CDX_CPE_NAT; then remove_rules;return 1;fi
 if ! iptables -N CDX_CPE_FWD;then remove_rules;return 1;fi
 FWD_CREATED=1
 if ! iptables -A CDX_CPE_FWD -i "$LAN_IF" -o "$WAN_IF" -s 192.168.67.0/24 -j ACCEPT || ! iptables -A CDX_CPE_FWD -i "$WAN_IF" -o "$LAN_IF" -d 192.168.67.0/24 -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT || ! iptables -I FORWARD 1 -i "$LAN_IF" -j CDX_CPE_FWD || ! iptables -I FORWARD 1 -o "$LAN_IF" -j CDX_CPE_FWD;then remove_rules;return 1;fi
 echo 1 >/proc/sys/net/ipv4/ip_forward
 echo "WAN_FORWARD_READY iface=$WAN_IF"
 echo WAN_FORWARD_RULES_INSTALLED
 return 0
}
exec > "$D/latest.log" 2>&1
echo CPE_TRIAL_ARMED
cat /proc/uptime
sync
sleep 10
"$D/kmsg-recorder" "$D/kernel-live.log" & KMSG_PID=$!
sleep 1
if ! insmod "$D/abi_selftest.ko";then echo ABI_GATE_FAILED;exit 1;fi
rmmod abi_selftest || exit 1
echo ABI_GATE_PASS
[ ! -d /sys/module/r8152 ] || rmmod r8152 || exit 1
[ -d /sys/module/mii ] || insmod "$D/mii.ko" || exit 1
insmod "$D/udx710_host_probe.ko" enable_host=1 timeout_s=600 || exit 1
echo HOST_LOAD_OK
selected=; MODULE_PRODUCT=; DRIVER_PID=
ensure_adapter() {
 [ -z "$DRIVER_PID" ] || ! kill -0 "$DRIVER_PID" 2>/dev/null || return
 for u in /sys/bus/usb/devices/*;do
  [ -r "$u/idVendor" ] && [ -r "$u/idProduct" ] || continue
  product=$(cat "$u/idProduct")
  [ "$(cat "$u/idVendor")" = 0bda ] || continue
  case "$product" in 8153|8156) ;; *) continue;;esac
  key="$u:$(cat "$u/devnum"):$product"
  [ "$selected" != "$key" ] || return
  if [ "$MODULE_PRODUCT" != "$product" ] && [ -d /sys/module/r8152 ];then
   rmmod r8152 || { echo DRIVER_UNLOAD_FAILED;return; }
  fi
  "$D/usb-select-vendor" "$u" || { echo CONFIGURATION_FAILED;return; }
  selected=$key
  module="$D/r8152-rtl8156-dual.ko"
  [ "$product" != 8153 ] || module="$D/r8152-rtl8153-noreset.ko"
  echo "SELECTED_DRIVER=$module"
  echo "SELECTED_USB_DEVICE=$selected"
  echo "$product" > "$D/adapter-product"
  if [ ! -d /sys/module/r8152 ];then
   (insmod "$module";rc=$?;echo DRIVER_LOAD_STATUS=$rc) > "$D/r8152-load.log" 2>&1 &
   DRIVER_PID=$!
  fi
  MODULE_PRODUCT=$product
  return
 done
}

i=0
while [ "$i" -lt 270 ] || { [ "$CONFIRMED" = 1 ] && [ -f "$D/keep-running" ]; };do
 if [ -n "$LAN_IF" ] && [ ! -e "/sys/class/net/$LAN_IF/device" ];then
  echo ADAPTER_DISCONNECTED
  [ ! -r "$D/ipv6-lan.sh" ] || sh "$D/ipv6-lan.sh" stop || :
  [ -z "$DHCP_PID" ] || kill "$DHCP_PID" 2>/dev/null || :
  DHCP_PID=
  remove_rules
  LAN_IF=;selected=
  echo WAITING_ADAPTER > "$D/state"
 fi
 if [ -z "$LAN_IF" ];then ensure_adapter;fi
 if [ -z "$LAN_IF" ];then
  for n in /sys/class/net/*;do
   driver=$(readlink -f "$n/device/driver" 2>/dev/null)
   if [ "${driver##*/}" = r8152 ];then
    iface=${n##*/}
    if ip addr add 192.168.67.1/24 dev "$iface" && ip link set "$iface" up;then
     LAN_IF=$iface;echo LAN_INTERFACE_READY=$LAN_IF
     start_dhcp
     echo LAN_READY > "$D/state"
     [ "$CONFIRMED" != 1 ] || echo RUNNING > "$D/state"
     if [ "${CPE_AUTO:-0}" = 1 ];then touch "$D/keep-running";fi
    fi
    break
   fi
  done
 fi
 if [ -n "$LAN_IF" ] && [ $((i%6)) = 0 ] && ! pidof connmand >/dev/null 2>&1;then
  boot_seconds=$(cut -d. -f1 /proc/uptime)
  if [ "$boot_seconds" -ge 120 ];then
   echo CELLULAR_MANAGER_RECOVERY
   nohup setsid /usr/sbin/connmand -n -I "$LAN_IF,usb0" </dev/null >"$D/connman-recovery.log" 2>&1 &
  fi
 fi
 if [ -n "$LAN_IF" ] && [ "$NAT_CREATED" = 0 ];then
  WAN_IF=$(ip route show default | awk '$1=="default"{for(j=1;j<=NF;j++)if($j=="dev"){print $(j+1);exit}}')
  case "$WAN_IF" in sipa_eth*) start_forwarding || :;; esac
 fi
 if [ -n "$LAN_IF" ] && [ $((i%6)) = 0 ] && [ -r "$D/dns-policy.sh" ];then
  sh "$D/dns-policy.sh"
 fi
 if [ -n "$LAN_IF" ] && [ -f "$D/dns-reload-request" ];then
  echo DNS_ADDRESS_SERVICES_REFRESH
  [ -z "$DHCP_PID" ] || kill "$DHCP_PID" 2>/dev/null || :
  start_dhcp
  [ ! -r "$D/ipv6-lan.sh" ] || sh "$D/ipv6-lan.sh" stop || :
  if [ "$NAT_CREATED" = 1 ] && [ -r "$D/ipv6-lan.sh" ];then sh "$D/ipv6-lan.sh" "$LAN_IF" "$WAN_IF" || :;fi
  rm -f "$D/dns-reload-request"
 fi
 if [ -n "$LAN_IF" ] && [ "$NAT_CREATED" = 1 ] && [ $((i%6)) = 0 ] && [ -r "$D/ipv6-lan.sh" ];then
  sh "$D/ipv6-lan.sh" "$LAN_IF" "$WAN_IF" || echo IPV6_SETUP_RETRY
 fi
 if [ $((i%10)) = 0 ];then
  echo SNAPSHOT_$i;cat /proc/uptime;cat /sys/class/extcon/extcon1/state
  if [ -n "$LAN_IF" ];then
   cat "/sys/class/net/$LAN_IF/carrier" 2>/dev/null || :
   cat "/sys/class/net/$LAN_IF/statistics/rx_packets" "/sys/class/net/$LAN_IF/statistics/tx_packets"
   awk -v iface="$LAN_IF" 'NR==1 || $6==iface' /proc/net/arp
   [ "$NAT_CREATED" != 1 ] || iptables -t nat -nvL CDX_CPE_NAT
  fi
  sync
 fi
 if [ -f "$D/keep-running" ] && [ -n "$LAN_IF" ] && [ "$CONFIRMED" = 0 ];then
  echo CONFIRMED_KEEP_HOST
  echo 1 >/sys/module/udx710_host_probe/parameters/keep_host
  CONFIRMED=1
  [ -z "$KMSG_PID" ] || kill "$KMSG_PID" 2>/dev/null || :
  KMSG_PID=
  echo RUNNING > "$D/state"
  sync
 fi
 if [ -n "$LAN_IF" ];then
  ip link set "$LAN_IF" up || :
  if ! ip addr show dev "$LAN_IF" | grep -q 'inet 192.168.67.1/24';then
   echo LAN_ADDRESS_RESTORE
   ip addr add 192.168.67.1/24 dev "$LAN_IF" || :
  fi
 fi
 if [ -n "$DHCP_PID" ] && ! kill -0 "$DHCP_PID" 2>/dev/null;then
  echo DHCP_RESTART
  start_dhcp
 fi
 if [ "$NAT_CREATED" = 1 ] && { ! iptables -t nat -C POSTROUTING -s 192.168.67.0/24 -j CDX_CPE_NAT 2>/dev/null || ! iptables -C FORWARD -i "$LAN_IF" -j CDX_CPE_FWD 2>/dev/null || ! iptables -C FORWARD -o "$LAN_IF" -j CDX_CPE_FWD 2>/dev/null; };then
  echo ROUTING_RULES_CHANGED_REBUILD
  remove_rules
  case "$WAN_IF" in sipa_eth*) start_forwarding || :;;esac
 fi
 if [ $((i%150)) = 0 ] && [ "$(wc -c < "$D/latest.log")" -gt 524288 ];then
  cp "$D/latest.log" "$D/latest.previous.log"
  exec > "$D/latest.log" 2>&1
  echo LOG_ROTATED
 fi
 i=$((i+1))
 if [ "$CONFIRMED" = 1 ] && [ -n "$LAN_IF" ];then sleep 5;else sleep 2;fi
done
echo RECOVERY_BEGIN
rmmod udx710_host_probe
echo HOST_UNLOAD_STATUS=$?
echo TEST_DONE
sync
