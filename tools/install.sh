#!/usr/bin/env bash
# install.sh <adb serial> <out folder>: the system onto the phone's partition "robustos", its boot image into RobustBoot's menu.
# The phone is in RobustBoot, with a partition named robustos (Partitions, unallocated space).
# Everything on that partition is replaced. No other partition is written, except the menu's folder on /cache.
set -euo pipefail
S=$1; O=$(cd "$2" && pwd); a() { adb -s "$S" shell "$@" </dev/null | tr -d '\r'; }
[ "$(a 'getprop ro.robustboot.version')" ] || { echo "the phone is not in RobustBoot"; exit 1; }
[ -z "$(a '[ -L /tmp/rb-op.lock ] && echo busy')" ] || { echo "RobustBoot is working"; exit 1; }
D=$(a 'readlink -f /dev/block/by-name/robustos'); case $D in /dev/*mmcblk*p*|/dev/*/mmcblk*p*) ;; *) echo "no partition named robustos"; exit 1 ;; esac
[ "$(a "sh /system/bin/rb-do.sh can-write robustos >/dev/null 2>&1; echo \$?")" = 0 ] || { echo "RobustBoot does not allow writing it"; exit 1; }
sz=$(wc -c < "$O/rootfs.img" | tr -d ' '); have=$(a "cat /sys/class/block/${D##*/}/size"); [ "$sz" -le $((have * 512)) ] || { echo "too small"; exit 1; }
want=$(shasum -a 256 "$O/rootfs.img" | cut -d' ' -f1)
t=$(a 'for d in /data/media/0 /sdcard1; do mountpoint -q $d 2>/dev/null || [ -d $d ] && { echo $d; break; }; done')
echo "sending ($((sz >> 20)) MiB, compressed)"
gzip -1 -c "$O/rootfs.img" > "$O/rootfs.img.gz"; adb -s "$S" push "$O/rootfs.img.gz" "$t/.robustos.gz" | tail -1
echo "writing $D"
a "umount $D 2>/dev/null; /rb/bin/busybox gunzip -c $t/.robustos.gz | /rb/bin/busybox dd of=$D bs=1048576 conv=fsync iflag=fullblock 2>&1 | tail -1; rm -f $t/.robustos.gz; echo 3 > /proc/sys/vm/drop_caches"
got=$(a "head -c $sz $D | sha256sum" | cut -d' ' -f1); [ "$got" = "$want" ] || { echo "reads back differently"; exit 1; }
adb -s "$S" push "$O/boot.img" /tmp/robustos-boot.img | tail -1
a "/rb/bin/e2fsck -fy $D >/dev/null 2>&1; /rb/bin/resize2fs $D 2>&1 | tail -1
mkdir -p /tmp/lr /tmp/lv && mount -t ext4 $D /tmp/lr || { echo 'does not mount'; exit; }
v=/dev/block/mapper/vendor; mount -t \$(/rb/bin/blkid -o value -s TYPE \$v) -o ro \$v /tmp/lv 2>/dev/null   # the graphics chip's firmware, from the phone's own Android
mkdir -p /tmp/lr/usr/lib/firmware/qcom; for f in a530_pm4.fw a530_pfp.fw a506_zap.mdt a506_zap.b00 a506_zap.b01 a506_zap.b02 a506_zap.elf; do cp /tmp/lv/firmware/\$f /tmp/lr/usr/lib/firmware/qcom/; done
ls /tmp/lr/usr/lib/firmware/qcom | wc -l; umount /tmp/lv; umount /tmp/lr
i=/cache/robustboot/items/robustos-linux; mkdir -p \$i; cp /tmp/robustos-boot.img \$i/boot.img; h=\$(sha256sum \$i/boot.img | cut -d' ' -f1)
printf 'name=RobustOS-Linux\nkind=linux\nkernel=$(cat "$O/kernel.txt")\nwhere=Internal eMMC (its own partition)\nuses=robustos:sys,modem:fw,persist:fw\nsha256=%s\n' \$h > \$i/item; sync; cat \$i/item"
