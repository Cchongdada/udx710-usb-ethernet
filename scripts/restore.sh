#!/bin/sh
set -eu
B=${LINK_BACKUP:?}
case "$B" in /mnt/userdata/link-cpe-backups/*) ;; *) exit 1;;esac
[ -f "$B/backup-complete" ] && [ -f "$B/destinations" ]
# Loaded services are deliberately left alone until the user's next reboot.
while IFS= read -r p; do
 case "$p" in mnt/userdata/codex-usb-test/*|home/root/9527/www/index.html|home/root/9527/www/theme.css|home/root/9527/www/app.js|home/root/9527/www/legacy.js|etc/rc5.d/S99zy-codex-cpe-panel|etc/rc5.d/S99zz-codex-cpe) ;; *) echo 'Invalid restore path'; exit 1;;esac
 if [ -f "$B/present" ] && grep -Fxq "$p" "$B/present"; then
  [ -f "$B/files/$p" ] || exit 1
  mkdir -p "/${p%/*}"
  cp -p "$B/files/$p" "/$p.link-restore"
  mv "/$p.link-restore" "/$p"
 else
  rm -f "/$p"
 fi
done <"$B/destinations"
sync
echo RESTORED_REBOOT_MANUALLY
