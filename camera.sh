#!/usr/bin/env bash
# camera.sh <out folder>: builds KDE's camera app, plasma-camera, with patches/plasma-camera.patch, for the image. Runs in Docker, natively on an
# arm64 computer. build.sh calls it when <out>/plasma-camera is missing or older than the patch. The version must be the one of Ubuntu's package.
# The patch: a small preview (the package asks for the sensor's full size, 50 MB a picture), full size only for a photo; each picture is copied
# before it is shown; dark pictures are lightened by their gamma; stronger colours; photos of quality 90.
set -euo pipefail
cd "$(dirname "$0")"; mkdir -p "$1"; OUT=$(cd "$1" && pwd)
docker run --rm -v "$PWD/patches":/patches:ro -v "$OUT":/out ubuntu:26.04 bash -ec '
export DEBIAN_FRONTEND=noninteractive; run() { "$@" > /tmp/log 2>&1 || { tail -30 /tmp/log; exit 1; }; }
sed -i "s/^Types: deb$/Types: deb deb-src/" /etc/apt/sources.list.d/ubuntu.sources
run apt-get update; run apt-get build-dep -y plasma-camera; run apt-get install -y ninja-build g++ patch dpkg-dev
mkdir /b; cd /b; run apt-get source plasma-camera; cd plasma-camera-*/; run patch -p1 -i /patches/plasma-camera.patch
run cmake -B o -G Ninja -DCMAKE_BUILD_TYPE=Release -DBUILD_TESTING=OFF .; run ninja -C o
f=$(find o -type f -name plasma-camera); strip "$f"; cp "$f" /out/plasma-camera; ls -la /out/plasma-camera'
