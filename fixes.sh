#!/bin/sh
# fixes.sh <root> <camera app>: our versions of packaged files, each with its reason. Run once, while the image is made.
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
# Mesa, two faults, both corrected in Ubuntu's library itself:
# 1. it hangs the browser and whatever else draws with 4 samples and a depth buffer: patches/mesa-freedreno-msaa-depth.patch says
#    why; the two multiplications are taken out
# 2. small icons with wrong blocks in them: where the colour and depth caches lie in the chip's memory (RB_CCU_CNTL) was one
#    number for all chips, right for Adreno 530 only. Newer Mesa has it per chip (fd5_ccu_cntl_gmem, fd5_ccu_cntl_bypass); these
#    are its values for Adreno 505: 0x7c13c080 -> 0x7f03f000, 0x10000000 -> 0x04000000
# The library's name holds the version, so this version is held as well:
# to get Mesa's updates again: apt-mark unhold mesa-libgallium
g=/usr/lib/aarch64-linux-gnu/libgallium-26.2.4-1ubuntu1~26.04.1.so
[ -f "$R$g" ] || { echo "fixes.sh: another version of Mesa: look at this fix again"; exit 1; }
fix $g
python3 - "$R$g" <<'X'
import sys
f = open(sys.argv[1], "r+b")
for at, old, new in ((0xc2c528, 0x1b017c01, 0xd503201f), (0xc2c53c, 0x1b017c00, 0x2a0103e0),    # mul w1,w0,w1 -> nop; mul w0,w0,w1 -> mov w0,w1
                     (0xc66bb0, 0x52981001, 0x529e0001), (0xc66bb4, 0x72af8261, 0x72afe061),    # fd5_emit_tile_init
                     (0xc66598, 0x52a20003, 0x52a08003), (0xc5e6a4, 0x52a20001, 0x52a08001)):   # fd5_emit_sysmem_prep, fd5_clear
    f.seek(at); assert f.read(4) == old.to_bytes(4, "little"), "Mesa has changed: look at this fix again"
    f.seek(at); f.write(new.to_bytes(4, "little"))
X
if [ -n "$R" ]; then chroot "$R" apt-mark hold mesa-libgallium; else apt-mark hold mesa-libgallium; fi
# Lomiri's own sizes: from GRID_UNIT_PX, not from the screen's scale, which is 1 (see rootfs/usr/local/lib/lomiri-scale)
fix /usr/share/lomiri/ShellScreen.qml '    title: "Lomiri Shell"' '    title: "Lomiri Shell"

    Component.onCompleted: units.gridUnit = internalGu'
# Mir waits until a picture is on the screen before the next one is begun. Processor and graphics chip then work one after the other, 18 ms a
# picture instead of 16.7, and every second turn of the screen is missed: 33 pictures a second while swiping. Without the wait (Mir's own way
# with two screens): 52. DisplaySink::post(), "if (outputs.size() == 1) wait_for_page_flip();"
m=/usr/lib/aarch64-linux-gnu/mir/server-platform/graphics-gbm-kms.so.23
fix $m
python3 - "$R$m" <<'X'
import sys, struct
f = open(sys.argv[1], "r+b"); d = f.read(); p = struct.pack("<4I", 0x39436260, 0x370000e0, 0xd2800654, 0xf9006a7f)
assert d.count(p) == 1, "Mir has changed: look at this fix again"
f.seek(d.index(p) + 4); f.write(struct.pack("<I", 0xd503201f))    # tbnz w0,#0,<wait> -> nop
X
if [ -n "$R" ]; then chroot "$R" apt-mark hold mir-platform-graphics-gbm-kms23; else apt-mark hold mir-platform-graphics-gbm-kms23; fi
# The camera app, built with our patch: camera.sh says what it changes
fix /usr/bin/plasma-camera
cat "$2" > "$R/usr/bin/plasma-camera"
