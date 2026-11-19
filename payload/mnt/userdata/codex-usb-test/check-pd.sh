#!/bin/sh
PATH=/sbin:/bin:/usr/sbin:/usr/bin
export PATH
D=/mnt/userdata/codex-usb-test
trap 'rmdir /tmp/codex-pd-probe.lock 2>/dev/null' EXIT
WAN=$(ip route show default | awk '$1=="default"{for(i=1;i<=NF;i++)if($i=="dev"){print $(i+1);exit}}')
case "$WAN" in sipa_eth[0-9]) ;; *) printf '{"state":"no-wan"}\n' >"$D/pd-result.json";exit;;esac
if "$D/pd-probe" "$WAN" >"$D/pd-result.json.new";then mv "$D/pd-result.json.new" "$D/pd-result.json";else printf '{"state":"error"}\n' >"$D/pd-result.json";fi
