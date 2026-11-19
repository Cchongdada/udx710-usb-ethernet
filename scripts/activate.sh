#!/bin/sh
set -eu
S=${LINK_STAGE:?}
B=${LINK_BACKUP:?}
D=/mnt/userdata/codex-usb-test
W=/home/root/9527/www
case "$S" in /mnt/userdata/.link-cpe-stage-*) ;; *) exit 1;;esac
case "$B" in /mnt/userdata/link-cpe-backups/*) ;; *) exit 1;;esac
[ -f "$S/destinations" ] && [ -f "$S/checksums" ]
# No runtime process is stopped and no module is loaded by this installer.
umask 077
mkdir -p "$B/files"
chmod 700 /mnt/userdata/link-cpe-backups "$B"
cp "$S/restore.sh" "$B/restore.sh"
cp "$S/destinations" "$B/destinations"
printf '%s\n' home/root/9527/www/legacy.js >>"$B/destinations"
for n in enabled dns-mode archive-backup archive-version carrier-dns.txt preferred-dns.txt; do printf 'mnt/userdata/codex-usb-test/%s\n' "$n" >>"$B/destinations"; done
while IFS= read -r p; do
 case "$p" in mnt/userdata/codex-usb-test/*|home/root/9527/www/*|etc/rc5.d/S99zy-codex-cpe-panel|etc/rc5.d/S99zz-codex-cpe) ;; *) exit 1;;esac
 [ ! -L "/$p" ] || { echo "Refuse symlink destination: $p"; exit 1; }
 if [ -e "/$p" ]; then
  mkdir -p "$B/files/${p%/*}"
  cp -p "/$p" "$B/files/$p"
  echo "$p" >>"$B/present"
 fi
done <"$B/destinations"
: >"$B/backup-complete"
rollback() { LINK_BACKUP="$B" sh "$B/restore.sh"; }
trap rollback EXIT
cd "$S"
sha256sum -c checksums >/dev/null
while IFS= read -r p; do
 mkdir -p "/${p%/*}"
 cp "$S/files/$p" "/$p.link-new"
 case "$p" in *.sh|*/cgi-bin/*|etc/rc5.d/*|*.ko|*/dnsmasq|*/miniupnpd|*/cpe-dns|*/pd-probe|*/kmsg-recorder|*/usb-select-vendor) chmod 755 "/$p.link-new";; *) chmod 644 "/$p.link-new";;esac
 mv "/$p.link-new" "/$p"
done <"$S/destinations"
# Keep the original author's script on the device; it is not distributed here.
# Archive idempotence: always derive legacy.js from the untouched index.js.
if [ ! -f "$S/files/home/root/9527/www/legacy.js" ]; then
 cp "$W/index.js" "$W/legacy.js.link-new"
 chmod 644 "$W/legacy.js.link-new"
 mv "$W/legacy.js.link-new" "$W/legacy.js"
fi
if [ ! -f "$B/files/mnt/userdata/codex-usb-test/capture.sh" ]; then touch "$D/enabled"; fi
[ -e "$D/carrier-dns.txt" ] || : >"$D/carrier-dns.txt"
[ -e "$D/preferred-dns.txt" ] || : >"$D/preferred-dns.txt"
[ -s "$D/dns-mode" ] || printf 'auto\n' >"$D/dns-mode"
printf '%s\n' "$B" >"$D/archive-backup"
chmod 600 "$D/archive-backup"
printf '1.0.0\n' >"$D/archive-version"
# Do not copy previous operator DNS, adapter verification flags, tokens or leases.
# Every new installation discovers those from its own cellular connection.
sync
trap - EXIT
echo 'INSTALL_OK_REBOOT_MANUALLY'
echo "BACKUP=$B"
