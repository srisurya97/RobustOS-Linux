#!/usr/bin/env bash
# packages.sh <out folder>: builds the four packages of Ubuntu Touch that need a change, with patches/<name>.patch, for the image. Runs in
# Docker, natively on an arm64 computer; about 20 minutes. build.sh calls it when a patch or this file has changed.
#   trust-store              asks "may this app know your location?" and keeps the answers. Not in Ubuntu 26.04 nor in the Lomiri team's archive.
#                            Patch: apps from Debian packages too (icons by name, no folder of the user's own apps); says why it could not ask
#   lomiri-location-service  built with trust-store (Ubuntu's package grants everything), and newer than it: switching location off hung it.
#                            Patch: without AppArmor in the kernel an app is known by its systemd unit; after "off" and "on", or after the last app
#                            had stopped, no app got a position any more (the count of waiting apps was lost)
#   lomiri-system-settings   its pages "App permissions" and "Location", which the package leaves out
#   lomiri-telephony-service an answered call had no screen when the news of the answer came after the call itself: it waits up to 2 s for it
# They are held in the image (apt-mark hold), or an update would bring the unpatched ones back.
set -euo pipefail
cd "$(dirname "$0")"; mkdir -p "$1"; OUT=$(cd "$1" && pwd)
docker run --rm -v "$PWD/patches":/patches:ro -v "$OUT":/out ubuntu:26.04 bash -ec '
export DEBIAN_FRONTEND=noninteractive DEB_BUILD_OPTIONS="nocheck nodoc parallel=4"
run() { "$@" > /tmp/log 2>&1 || { tail -40 /tmp/log | cut -c1-300; exit 1; }; }
K=6BF970E6964F453291FDB4FEA903F8BB602BF71C; P=https://ppa.launchpadcontent.net/lomiri/builds/ubuntu   # ppa:lomiri/builds, as in inside.sh
G=https://gitlab.com/ubports/development/core
run apt-get update; run apt-get install -y --no-install-recommends ca-certificates curl gnupg git patch dpkg-dev devscripts equivs build-essential
curl -fsS "https://keyserver.ubuntu.com/pks/lookup?op=get&options=mr&search=0x$K" | gpg --import -q; mkdir -p /etc/apt/keyrings; gpg --export $K > /etc/apt/keyrings/lomiri.gpg
printf "deb [signed-by=/etc/apt/keyrings/lomiri.gpg] $P resolute main\ndeb-src [signed-by=/etc/apt/keyrings/lomiri.gpg] $P resolute main\n" > /etc/apt/sources.list.d/lomiri.list
run apt-get update; rm -f /out/*.deb; mkdir /b
fetch() { mkdir /b/$1; cd /b/$1; run git init -q; run git fetch -q --depth 1 $G/$1.git $2; run git checkout -q FETCH_HEAD; }
src() { cd /b; run apt-get source $1; cd /b/$1-*/; }
make() {   # name [version]: in its folder
    run patch -p1 -i /patches/$1.patch; v=${2:-$(dpkg-parsechangelog -S Version)+robustos1}
    sed -i "1s/(.*)/($v)/" debian/changelog; run apt-get build-dep -y --no-install-recommends ./; run dpkg-buildpackage -b -uc -us -d; echo "$1 $v"; }
fetch trust-store 4b57029d081255d909f8a2abaf830194320086c6; make trust-store 2.0.4-1robustos1
run apt-get install -y --no-install-recommends /b/libtrust-store2_*.deb /b/libtrust-store-dev_*.deb
# the program from its repository, the packaging from the archive
src lomiri-location-service; mv debian /b/lls-debian
fetch lomiri-location-service 92e228be259b78fd01863a99ccd37a77aa3624e0; rm -rf debian; mv /b/lls-debian debian; rm -rf debian/patches; echo "3.0 (native)" > debian/source/format
grep -q ENABLE_TRUST_STORE=OFF debian/rules; sed -i s/ENABLE_TRUST_STORE=OFF/ENABLE_TRUST_STORE=ON/ debian/rules; make lomiri-location-service 3.4.1+git20261105-2robustos1
src lomiri-system-settings; make lomiri-system-settings
src lomiri-telephony-service; make lomiri-telephony-service
cd /b; cp libtrust-store2_*.deb trust-store-bin_*.deb liblomiri-location-service3_*.deb lomiri-location-service-bin_*.deb lomiri-location-service-qt?-plugin_*.deb \
    lomiri-system-settings_*.deb liblomirisystemsettings1_*.deb liblomirisystemsettingsprivate0.0_*.deb lomiri-telephony-service_*.deb qml-module-lomiri-telephony*.deb /out/'
cat patches/{trust-store,lomiri-location-service,lomiri-system-settings,lomiri-telephony-service}.patch packages.sh | shasum | cut -d" " -f1 > "$OUT/made-of"
ls "$OUT"
