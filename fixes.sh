#!/bin/sh
# fixes.sh <root>: our versions of packaged files, each with its reason. Run once, while the image is made.
# dpkg-divert says that the file is ours: apt puts the package's version beside it, as <file>.distrib, now and at every update.
# To go back to the package's version: rm <file>; dpkg-divert --rename --remove <file>
set -e
R=$1; q=/usr/share/lomiri-terminal-app/qml/Settings
fix() { f=$1; dpkg-divert --root "$R" --quiet --local --rename --divert "$f.distrib" --add "$f"; shift
    rm -f "$R$f"; cp "$R$f.distrib" "$R$f"
    while [ $# -gt 0 ]; do
        A=$1 B=$2 awk 'BEGIN {RS = "\001"; a = ENVIRON["A"]; b = ENVIRON["B"]} {i = index($0, a); if (!i) exit 1; printf "%s", substr($0, 1, i - 1) b substr($0, i + length(a))}' "$R$f" > "$R$f.new" ||
            { echo "fixes.sh: $f has changed: look at this fix again"; exit 1; }
        cat "$R$f.new" > "$R$f"; rm "$R$f.new"; shift 2
    done; }
# Terminal: its settings are 60 units wide, a phone's screen 51: the arrow that closes them was outside
fix $q/SettingsWindow.qml "width: settingsPage.implicitWidth" "width: Math.min(settingsPage.implicitWidth, units.gu(48))" \
    "height: settingsPage.implicitHeight" "height: Math.min(settingsPage.implicitHeight, units.gu(80))"
# ... and the box of the font size is too narrow for a number
fix $q/SettingsInterfaceSection.qml "width: units.gu(9)" "width: units.gu(11)"
# Mesa: hangs the browser and whatever else draws with 4 samples and a depth buffer. patches/mesa-freedreno-msaa-depth.patch says why;
# here the two multiplications are taken out of Ubuntu's library. Its name holds the version, so this version is held as well:
# to get Mesa's updates again: apt-mark unhold mesa-libgallium
g=/usr/lib/aarch64-linux-gnu/libgallium-26.2.4-1ubuntu1~26.04.1.so
[ -f "$R$g" ] || { echo "fixes.sh: another version of Mesa: look at this fix again"; exit 1; }
fix $g
python3 - "$R$g" <<'X'
import sys
f = open(sys.argv[1], "r+b")
for at, old, new in ((0xc2c528, 0x1b017c01, 0xd503201f), (0xc2c53c, 0x1b017c00, 0x2a0103e0)):   # mul w1,w0,w1 -> nop; mul w0,w0,w1 -> mov w0,w1
    f.seek(at); assert f.read(4) == old.to_bytes(4, "little"), "Mesa has changed: look at this fix again"
    f.seek(at); f.write(new.to_bytes(4, "little"))
X
if [ -n "$R" ]; then chroot "$R" apt-mark hold mesa-libgallium; else apt-mark hold mesa-libgallium; fi
