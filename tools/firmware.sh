#!/usr/bin/env bash
# firmware.sh <adb serial> <folder>: collects the firmware the zip carries, from a phone that runs this system or is in
# RobustBoot. Only files that are the same on every phone of the model: signed releases of the makers, from the modem partition
# (sound and sensors: adsp, Wi-Fi and Bluetooth: wcnss, video: venus, calls and GPS: mba, modem) and Android's vendor (graphics). Never from persist,
# modemst, fsg: those hold what belongs to one single phone.
# The files are not part of this repository: they belong to Qualcomm and Xiaomi.
set -euo pipefail
S=$1; mkdir -p "$2"; F=$(cd "$2" && pwd); a() { adb -s "$S" shell "$@" </dev/null | tr -d '\r'; }
a 'd=/tmp/fw; rm -rf $d; mkdir -p $d/m $d/out/qcom $d/v; p=$(for u in /sys/class/block/*/uevent; do grep -qx PARTNAME=modem $u && sed -n "s/^DEVNAME=//p" $u; done)
[ -b /dev/$p ] && p=/dev/$p || p=/dev/block/$p; mount -t vfat -o ro $p $d/m || exit 1
for f in $d/m/image/*; do n=$(basename $f | tr A-Z a-z); case $n in adsp.*|wcnss.*|venus.*|mba.mbn|modem.*) cp $f $d/out/$n ;; esac; done; cp -r $d/m/image/modem_pr $d/out/; umount $d/m
v=/usr/lib/firmware; [ -f $v/qcom/a530_pm4.fw ] && v=$v/qcom || { mount -t ext4 -o ro /dev/block/mapper/vendor $d/v 2>/dev/null; v=$d/v/firmware; }
for f in a530_pm4.fw a530_pfp.fw a506_zap.mdt a506_zap.b00 a506_zap.b01 a506_zap.b02 a506_zap.elf; do cp $v/$f $d/out/qcom/; done; umount $d/v 2>/dev/null; true' >&2
adb -s "$S" pull /tmp/fw/out/. "$F/" >/dev/null; a 'rm -rf /tmp/fw'
for f in mba.mbn modem.mdt adsp.mdt wcnss.mdt venus.mdt qcom/a530_pm4.fw qcom/a530_pfp.fw qcom/a506_zap.mdt; do [ -s "$F/$f" ] || { echo "missing: $f"; exit 1; }; done
(cd "$F"; rm -f SHA256SUMS; find . -type f ! -name '.*' ! -name SHA256SUMS* | sort | sed 's#^\./##' | xargs shasum -a 256 > SHA256SUMS); echo "$(wc -l < "$F/SHA256SUMS") files, $(du -sh "$F" | cut -f1)"
