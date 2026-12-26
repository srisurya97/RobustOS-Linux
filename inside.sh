#!/bin/bash
# In the container: the root file system, then the boot image
set -euo pipefail
S=resolute; W=/w; T=$W/base
PPA=https://ppa.launchpadcontent.net/lomiri/builds/ubuntu; KEY=6BF970E6964F453291FDB4FEA903F8BB602BF71C   # ppa:lomiri/builds
pk=$(sed 's/#.*//' /src/packages.list | tr -s ' \n' ',' | sed 's/^,//; s/,$//')
want=$(echo "$S $PPA $pk" | sha256sum | cut -c1-16)
if [ "$(cat $W/base.id 2>/dev/null)" != "$want" ]; then
    rm -rf /tmp/gpg $T.new; mkdir -m 700 /tmp/gpg
    curl -fsS "https://keyserver.ubuntu.com/pks/lookup?op=get&options=mr&search=0x$KEY" | gpg --homedir /tmp/gpg --import -q
    gpg --homedir /tmp/gpg --export $KEY > $W/lomiri.gpg; [ -s $W/lomiri.gpg ] || { echo "no key"; exit 1; }
    M=http://ports.ubuntu.com
    mmdebstrap --mode=root --format=directory --variant=important --include="$pk" --aptopt='APT::Install-Recommends "false"' \
        --customize-hook="mkdir -p \$1/etc/apt/keyrings; cp $W/lomiri.gpg \$1/etc/apt/keyrings/lomiri.gpg" \
        $S $T.new "deb $M $S main universe" "deb $M $S-updates main universe" "deb $M $S-security main universe" \
        "deb [signed-by=$W/lomiri.gpg] $PPA $S main"
    rm -rf $T; mv $T.new $T; echo "$want" > $W/base.id
fi
R=$W/root; rm -rf $R; cp -a $T $R
sed -i "s|$W/lomiri.gpg|/etc/apt/keyrings/lomiri.gpg|" $R/etc/apt/sources.list $R/etc/apt/sources.list.d/* 2>/dev/null || true
cp -r --no-preserve=ownership /src/rootfs/. $R/; chmod 755 $R/usr/local/sbin/* $R/usr/local/lib/*
for x in qmi-gps gps-relay; do gcc -O2 -Wall -s -o $R/usr/local/sbin/$x /src/src/$x.c; done
# the packages with a change of ours (packages.sh); held, or an update would bring the unpatched ones back
mkdir $R/tmp/p; cp /packages/*.deb $R/tmp/p/; chroot $R sh -ec 'dpkg -i /tmp/p/*.deb > /tmp/p/log 2>&1 || { tail -20 /tmp/p/log; exit 1; }; for d in /tmp/p/*.deb; do dpkg-deb -f $d Package; done | xargs apt-mark hold'; rm -rf $R/tmp/p
sh /src/fixes.sh $R /camera/plasma-camera || exit 1
V=$(cat /kernel/version.txt); mkdir -p $R/usr/lib/modules; tar -xf /kernel/mods.tar -C $R/usr lib/modules/$V --no-same-owner
mkdir -p $R/usr/lib/firmware; (cd /firmware; cut -d" " -f3 SHA256SUMS | tar -cf - -T -) | tar -xf - -C $R/usr/lib/firmware --no-same-owner; chmod -R u=rwX,go=rX $R/usr/lib/firmware
python3 /src/bootimg.py take /programs.img rb/bin/adbd $R/usr/local/sbin/adbd-usb; chmod 755 $R/usr/local/sbin/adbd-usb
echo robustos > $R/etc/hostname; echo "127.0.0.1 localhost robustos" > $R/etc/hosts
echo "PARTLABEL=robustos / ext4 defaults,noatime 0 1" > $R/etc/fstab
chroot $R /bin/bash -e <<'C'
echo "en_US.UTF-8 UTF-8" > /etc/locale.gen; locale-gen >/dev/null; echo LANG=en_US.UTF-8 > /etc/default/locale
g=""; for x in sudo video render audio input netdev plugdev dialout bluetooth; do getent group $x >/dev/null && g=$g,$x; done
useradd -m -s /bin/bash -c Phone -G "${g#,}" phone; passwd -d phone >/dev/null   # no password yet: Lomiri asks for one at the first start
systemctl enable adb-usb.service bt-address.service screen-keys.service watchdogs.service NetworkManager.service lightdm.service >/dev/null 2>&1
systemctl mask motd-news.timer e2scrub_all.timer ua-timer.timer systemd-networkd-wait-online.service NetworkManager-wait-online.service >/dev/null 2>&1
# not needed here, for memory: scripts for systemd-networkd (NetworkManager is used), a second system log; printing starts when something prints
systemctl mask networkd-dispatcher.service rsyslog.service syslog.socket >/dev/null 2>&1
systemctl disable cups.service >/dev/null 2>&1; systemctl enable cups.socket cups.path >/dev/null 2>&1
# the modem: only our own service may start it, with copies of its storage (the package's writes to the partitions)
systemctl mask rmtfs.service rmtfs-dir.service >/dev/null 2>&1; systemctl disable gpsd.service qrtr-ns.service >/dev/null 2>&1
systemctl enable modem.service tqftpserv.service ofono.service qmi-gps.service gps-relay.service gpsd.socket >/dev/null 2>&1
# ringtone and message sound: the preset paths (sounds/ubuntu) do not exist in Ubuntu
mkdir -p -m 775 /var/lib/AccountsService/users; printf "[com.lomiri.touch.AccountsService.Sound]\nIncomingCallSound='/usr/share/sounds/lomiri/ringtones/Ubuntu.ogg'\nIncomingMessageSound='/usr/share/sounds/lomiri/notifications/Xylo.ogg'\n\n[User]\nSystemAccount=false\n" > /var/lib/AccountsService/users/phone; chmod 600 /var/lib/AccountsService/users/phone
glib-compile-schemas /usr/share/glib-2.0/schemas
rm -f /etc/machine-id /var/lib/dbus/machine-id; touch /etc/machine-id; apt-get clean; rm -rf /var/lib/apt/lists/*
ls /usr/share/wayland-sessions /usr/share/xsessions /usr/share/lightdm/sessions 2>/dev/null || true
C
dpkg-query --admindir=$R/var/lib/dpkg -W > /out/packages.txt
v=$(cat /src/VERSION); u=$(sed -n 's/^VERSION_ID="\{0,1\}\([^"]*\).*/\1/p' $R/usr/lib/os-release)
# os-release: "RobustOS-UbuntuTouch" for the zip and whoever installs it; inside the system Lomiri shows "Ubuntu Touch" and Ubuntu's own version
rm -f $R/etc/os-release; sed -e "s/^PRETTY_NAME=.*/PRETTY_NAME=\"RobustOS-UbuntuTouch $v\"/" -e 's/^NAME=.*/NAME="Ubuntu Touch"/' \
    -e 's#^HOME_URL=.*#HOME_URL="https://github.com/srisurya97/RobustOS-UbuntuTouch"#' -e '/^SUPPORT_URL=/d; /^BUG_REPORT_URL=/d; /^PRIVACY_POLICY_URL=/d; /^LOGO=/d' \
    $R/usr/lib/os-release > /tmp/os-release; sed "s/^PRETTY_NAME=.*/$(grep ^PRETTY_NAME= $R/usr/lib/os-release)/" /tmp/os-release > $R/etc/os-release; echo "built on Ubuntu $u"
u=$(du -sm $R | cut -f1); rm -f /out/rootfs.img; truncate -s $((u * 104 / 100 + 100))M /out/rootfs.img   # little spare room: the zip holds files below 4 GiB
mke2fs -q -t ext4 -L robustos -O ^orphan_file,^metadata_csum_seed -d $R /out/rootfs.img; echo "rootfs: $u MiB, $(wc -l < /out/packages.txt) packages"
python3 /src/bootimg.py make /kernel/Image.gz-dtb /src/initramfs/init $R/usr/bin/busybox /out/boot.img
cp /kernel/version.txt /out/kernel.txt
python3 /src/zip.py /out/rootfs.img /out/boot.img /src/installer/update-binary /tmp/os-release "$v" /out/RobustOS-UbuntuTouch-$v.zip
