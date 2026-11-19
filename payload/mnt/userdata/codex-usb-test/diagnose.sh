#!/bin/sh
PATH=/sbin:/bin:/usr/sbin:/usr/bin
export PATH
D=/mnt/userdata/codex-usb-test
trap 'rmdir "$D/diagnosis.lock" 2>/dev/null' EXIT
exec >"$D/diagnosis.txt" 2>&1
echo 'LINK 联网诊断';date
link=false;[ "$(cat /sys/class/net/eth0/carrier 2>/dev/null)" != 1 ] || link=true
dhcp=false;pid=$(cat "$D/nic-managed.pid" 2>/dev/null);[ -n "$pid" ] || pid=$(cat "$D/nic-udhcpd.pid" 2>/dev/null)
case "$pid" in ''|*[!0-9]*) ;; *) kill -0 "$pid" 2>/dev/null && dhcp=true;;esac
WAN=$(ip route show default | awk '$1=="default"{for(i=1;i<=NF;i++)if($i=="dev"){print $(i+1);exit}}')
v4=false;v6=false;code4=000;code6=000
case "$WAN" in sipa_eth[0-9])
 server=$(awk '$1=="option"&&$2=="dns"{print $3;exit}' "$D/lan.conf")
 a4=$("$D/cpe-dns" "$WAN" "$server" www.msftconnecttest.com A 2>/dev/null | head -1)
 if [ -n "$a4" ];then
  code4=$(curl -4 --interface "$WAN" --noproxy '*' --resolve "www.msftconnecttest.com:80:$a4" -sS --connect-timeout 3 --max-time 6 -o "$D/diag-v4-body" -w '%{http_code}' http://www.msftconnecttest.com/connecttest.txt)
  [ "$code4" != 200 ] || v4=true
 fi
 aaaa=$("$D/cpe-dns" "$WAN" "$server" www.baidu.com AAAA 2>/dev/null | head -1)
 if [ -n "$aaaa" ];then
  code6=$(curl -6 --head --interface "$WAN" --noproxy '*' --resolve "www.baidu.com:443:[$aaaa]" -sS --connect-timeout 3 --max-time 6 -o "$D/diag-v6-body" -w '%{http_code}' https://www.baidu.com/)
  [ "$code6" != 200 ] || v6=true
 fi;;
esac
echo "网线载波: $link"
echo "DHCP 进程: $dhcp"
echo "蜂窝 IPv4 HTTP: $code4"
echo "蜂窝 IPv6 HTTP: $code6"
echo '说明：公网探测绑定蜂窝出口；局域网客户端端到端情况仍受终端路由和代理影响。'
printf '{"state":"done","link":%s,"dhcp":%s,"ipv4":%s,"ipv6":%s}\n' "$link" "$dhcp" "$v4" "$v6" >"$D/diagnosis.json.new"
mv "$D/diagnosis.json.new" "$D/diagnosis.json"
