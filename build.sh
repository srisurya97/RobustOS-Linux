#!/usr/bin/env bash
# build.sh <kernel folder> <programs.img> <firmware folder> <out folder>
#   kernel folder: what RobustBoot-linux's tools/testing/santoni/build.sh made (<O>/santoni): Image.gz-dtb,
#                  version.txt, and its mods/ as mods.tar, made with "tar cf mods.tar -C mods lib" (a Mac's disk loses files whose names differ only in case)
#   programs.img:  a RobustBoot image; its static adbd is taken for the developer's cable
#   firmware folder: what tools/firmware.sh collected (not part of this repository)
# Makes <out>/RobustOS-UbuntuTouch-<version>.zip, and the two images in it: rootfs.img (ext4), boot.img. Runs in Docker, natively on an arm64 computer.
set -euo pipefail
cd "$(dirname "$0")"; K=$(cd "$1" && pwd); P=$(cd "$(dirname "$2")" && pwd)/$(basename "$2"); F=$(cd "$3" && pwd); mkdir -p "$4"; OUT=$(cd "$4" && pwd)
(cd "$F" && shasum -a 256 -c SHA256SUMS >/dev/null) || { echo "the firmware is not complete"; exit 1; }
docker image inspect robustos-ubuntutouch:1 >/dev/null 2>&1 || docker build -t robustos-ubuntutouch:1 .   # (Dockerfile changed: docker rmi it first)
docker volume create robustos-ubuntutouch >/dev/null
[ "$OUT/camera/plasma-camera" -nt patches/plasma-camera.patch ] || ./camera.sh "$OUT/camera"
P4=$(cat patches/{trust-store,lomiri-location-service,lomiri-system-settings,lomiri-telephony-service}.patch packages.sh | shasum | cut -d" " -f1)
[ "$(cat "$OUT/packages/made-of" 2>/dev/null)" = "$P4" ] || ./packages.sh "$OUT/packages"
docker run --rm --privileged -v "$PWD":/src:ro -v "$K":/kernel:ro -v "$P":/programs.img:ro -v "$F":/firmware:ro -v "$OUT/camera":/camera:ro -v "$OUT/packages":/packages:ro -v robustos-ubuntutouch:/w -v "$OUT":/out robustos-ubuntutouch:1 /src/inside.sh
