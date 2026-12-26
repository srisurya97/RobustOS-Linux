# From zero to a home screen

How RobustOS-UbuntuTouch came to be on a Xiaomi Redmi 4X (santoni): every source, every build step, every fault and how its cause was found, so that
you can understand it and do it again. State: 25 December 2026, version 0.1, tried on one phone. The Redmi Note 5A Prime (ugg) is
in the same zip and has not been tried.

Two shorter documents go with it: [HOW-IT-WORKS.md](HOW-IT-WORKS.md) says how the finished system is put together,
[WORKLOG.md](WORKLOG.md) what works and what is open.

**Contents:** [1 The idea](#1-the-idea) · [2 The parts](#2-the-parts-and-where-they-come-from) · [3 The flow](#3-from-source-to-a-running-phone) ·
[4 The build computer](#4-the-build-computer) · [5 Fetching](#5-fetching-each-source) · [6 The kernel](#6-building-the-kernel) ·
[7 The zip](#7-building-the-zip) · [8 A start](#8-what-happens-in-a-start) · [9 Installing](#9-how-robustboot-installs-the-zip) ·
[10 The faults](#10-the-faults-in-the-order-they-came) · [11 Testing without writing](#11-testing-without-writing-to-the-phone) ·
[12 Measuring](#12-measuring-instead-of-guessing) · [13 Git](#13-the-git-flow) · [14 Open](#14-what-is-still-open) · [15 Glossary](#15-glossary)

## 1 The idea
A phone sold with Android has drivers in two halves: one in the maker's old kernel, one in closed Android libraries ("vendor"). Neither
works without the other. That leaves two ways to bring another system to it:

| Way | How | Price |
|---|---|---|
| with an Android layer (Halium, libhybris) | keep the maker's kernel and Android's drivers, run Linux beside them | bound to that old kernel and those libraries |
| **without one: this project** | a current kernel (Linux 7.4) with open drivers; above it an ordinary Linux | every part of the phone needs an open driver first |

The second way was possible because the kernel already drove the phone's screen, touch, graphics, sound, Wi-Fi and cameras. Then the phone is, for
the system above, just a small arm64 computer, and **Ubuntu can be installed as on a laptop**, from ordinary packages.

**Why Lomiri:** it is made for touch and is the interface of Ubuntu Touch. **Why Ubuntu 26.04:** the Lomiri team builds current
packages for it. postmarketOS was the first plan; it was dropped when the package archives were compared.

One consequence runs through this whole story: Lomiri grew up on phones *with* an Android layer. Where it expects a service from there, something is
missing here. The camera and the power button are examples.

## 2 The parts, and where they come from
| Part | Source | What we changed |
|---|---|---|
| kernel | [RobustBoot-linux](https://github.com/srisurya97/RobustBoot-linux): Linus's v7.4 + the work of [msm89x7-mainline](https://github.com/msm89x7-mainline/linux) + ours | drivers, device trees, configuration; all in that repository |
| base system | Ubuntu 26.04 ("resolute") for arm64, `ports.ubuntu.com` | the list of packages, settings |
| Lomiri, its apps, the browser (morph-browser) | the Lomiri team's archive [`ppa:lomiri/builds`](https://launchpad.net/~lomiri/+archive/ubuntu/builds) | two settings pages of the Terminal |
| graphics library | [Mesa](https://gitlab.freedesktop.org/mesa/mesa) 26.2.4, Ubuntu's package; driver "freedreno" for the Adreno 505 | two faults corrected in the library |
| cameras | [libcamera](https://libcamera.org) 0.7 (Ubuntu) and [Plasma Camera](https://invent.kde.org/plasma-mobile/plasma-camera) 2.1.1 (Ubuntu) | black level of both sensors, a start entry, the app built with our patch |
| permission question, location, settings, phone service | [trust-store](https://gitlab.com/ubports/development/core/trust-store) and [lomiri-location-service](https://gitlab.com/ubports/development/core/lomiri-location-service) at fixed commits; settings and phone service from the Lomiri team's archive | one patch each, see `packages.sh` |
| SIM, calls, messages | [oFono](https://git.kernel.org/pub/scm/network/ofono/ofono.git) 2.19 (Lomiri team's archive), `rmtfs`, `tqftpserv` (Ubuntu) | their services, see 10.9 |
| sound | PipeWire and WirePlumber (Ubuntu) | sound profiles for both phones, 16-bit samples |
| firmware: small programs for the chip's own processors | the phone itself, collected once by `tools/firmware.sh` | nothing |
| calibration: measured at the factory, different in every phone | the `persist` partition of the phone it runs on, at every start | nothing, and it is only read |
| `adbd` (developer's cable) | taken out of a RobustBoot image | nothing |
| boot menu and installer | [RobustBoot](https://github.com/srisurya97/RobustBoot) 0.6.3 or newer | - |

**Firmware and calibration are not the same thing.** Firmware is identical on every phone of the model, so it can be in the zip.
Calibration and addresses belong to a single phone and are never shipped.

**The firmware is not in this repository.** It belongs to Qualcomm and Xiaomi, and we know of no licence that allows passing it on.

## 3 From source to a running phone
```
 RobustBoot-linux          a phone with its        packages.list,         Ubuntu's archive,
 (kernel source)           Android, once           rootfs/, fixes.sh      ppa:lomiri/builds
       │                         │                  (this repository)            │
 tools/testing/            tools/firmware.sh              │                      │
 santoni/build.sh                │                        │                      │
       │                         │                        │                      │
 Image.gz-dtb, modules     firmware folder                │                      │
       └────────────┬────────────┴────────────────────────┴──────────────────────┘
                    ▼
             build.sh ──► inside.sh  (in a container)
                    │
          ┌─────────┴──────────┐
     rootfs.img             boot.img
     (the system, ext4)     (kernel + start program)
          └─────────┬──────────┘
                 zip.py
                    ▼
       RobustOS-UbuntuTouch-0.1.zip ──► RobustBoot: Install ──► partition + menu entry
                                                               │
                            home screen ◄── systemd ◄── init ◄─┘ start
```

## 4 The build computer
You need an **arm64 computer with Docker**. An Apple Silicon Mac is one: the containers then run natively, with no emulation. An
x86 computer has not been tried for the zip.

**Why containers?** A build needs exact versions of many tools. A container brings them along, leaves the computer as it was and
gives the same result next year.

| Container image | Made by | For |
|---|---|---|
| kernel | two Dockerfiles in RobustBoot, built in this order: `tools/kernel/Dockerfile` as `robustboot-kernel:1` (Debian 13, clang and lld 19), then `families/xiaomi/mi8937/kernel-mainline/Dockerfile` as `robustboot-kernel-mainline:1` (adds Rust) | the kernel |
| `robustos-ubuntutouch:1` | this repository's `Dockerfile`: Ubuntu 26.04, `mmdebstrap`, `e2fsprogs`, Python | the system and the zip; `build.sh` makes it by itself |

**The kernel source belongs in a Docker volume, not in a folder on the Mac.** Linux has files whose names differ only in
upper and lower case, and a Mac's disk normally treats those as the same file. For the same reason the kernel's modules travel as one `mods.tar`.

## 5 Fetching each source
**Kernel**
```sh
docker volume create rb-mainline
docker run --rm -it -v rb-mainline:/k robustboot-kernel-mainline:1 bash
cd /k && git clone -b robustboot-mainline-7.4 https://github.com/srisurya97/RobustBoot-linux linux-7.4
```
What this kernel has on top of Linux 7.4, newest first: `git log 87b69755c..` (that commit is "Linux 7.4"). About 40 % of it is ours, the rest is
the work of msm89x7-mainline and other developers, with their names on it.

**Ubuntu and Lomiri**: nothing to do. `inside.sh` downloads them while building. The key that signs the Lomiri archive is fetched by its full
fingerprint, so another key would not be accepted.

**Firmware**, once, from a phone that runs this system or is in RobustBoot:
```sh
tools/firmware.sh <adb serial> <firmware folder>
```
| Files | Runs | Taken from |
|---|---|---|
| `adsp.*` | sound and sensors | `modem` partition |
| `wcnss.*` | Wi-Fi and Bluetooth | `modem` partition |
| `venus.*` | video chip | `modem` partition |
| `a530_*`, `a506_zap.*` | graphics chip | Android's vendor, or `/usr/lib/firmware/qcom` of this system |

Both are opened read-only. The script never opens `persist`, `modemst` or `fsg`, which hold what belongs to one phone. At the end it writes `SHA256SUMS`.

**Mesa's source** is only needed to look for a fault, not for the build.

## 6 Building the kernel
```sh
cd /k/linux-7.4
tools/testing/santoni/build.sh /k/out-7.4-santoni
```
What the script does:

| Step | Why |
|---|---|
| puts three configurations on top of each other: `santoni_defconfig`, `pmos.config`, `santoni.config` | the base, what a Linux distribution needs, what this phone needs |
| checks that every line of `santoni.config` is still there afterwards ("LOST: ...") | the kernel silently drops an option whose requirement is missing |
| builds the kernel, the modules and the device trees of santoni and ugg | the **device tree** says what is connected where; there is no way to ask a phone for that |
| glues both device trees behind the kernel: `Image.gz-dtb` | this is how the bootloader expects it; it picks the one that fits the phone |
| installs the modules into `mods/` | drivers loaded only when needed |

Then collect three files for the zip in one folder:
```sh
cp /k/out-7.4-santoni/santoni/{Image.gz-dtb,version.txt} <kernel folder>/
tar cf <kernel folder>/mods.tar -C /k/out-7.4-santoni/santoni/mods lib     # "lib", not "."
```
**Trap:** with `.` instead of `lib` the names inside begin with `./lib/`, and the zip build stops with "Not found in archive".

## 7 Building the zip
```sh
./build.sh <kernel folder> <RobustBoot image> <firmware folder> <out folder>
```
The first run takes longer because it downloads everything; later ones took about 2 to 7 minutes here.

**`build.sh`** runs on your computer. It checks the firmware against `SHA256SUMS`, makes the container if needed and starts `inside.sh` in it.

**`inside.sh`** runs in the container:

| # | Step | What and why |
|---|---|---|
| 1 | base | `mmdebstrap` installs Ubuntu into a folder: only what `packages.list` names and what that strictly requires. The result is kept, and made new only when the list changes. |
| 2 | our files | copies `rootfs/` over it: services, settings, sound profiles |
| 3a | `packages.sh` | four packages built from source with our patches, installed and held |
| 3b | `fixes.sh` | our versions of packaged files, registered so that apt respects them |
| 4 | modules, firmware | to `/usr/lib/modules` and `/usr/lib/firmware` |
| 5 | `adbd` | `bootimg.py take` pulls it out of the RobustBoot image |
| 6 | inside the new system | language, the user `phone`, services on and off, settings compiled |
| 7 | `os-release` | the name "RobustOS-UbuntuTouch 0.1", which RobustBoot shows |
| 8 | `rootfs.img` | `mke2fs -d` turns the folder into one ext4 file. It has little spare room, because the zip holds files below 4 GiB; RobustBoot grows it to its partition |
| 9 | `boot.img` | `bootimg.py make`: kernel, device trees, `initramfs/init`, busybox and the command line, in Android's boot image format, because the bootloader and RobustBoot read that |
| 10 | the zip | `zip.py` |

**What is in the zip:**

| File | For |
|---|---|
| `META-INF/com/google/android/update-binary` | the installer, a shell script; `zip.py` writes the size and checksum of the system into it |
| `os-release` | the name, readable without unpacking the system |
| `boot.img` | kernel and start program |
| `rootfs.img` | the system; 3 GB unpacked, the whole zip about 830 MiB |

## 8 What happens in a start
```
RobustBoot's menu
  │  loads boot.img and jumps into the new kernel (kexec); boot and recovery are not written
  ▼
Linux 7.4      reads the device tree, starts the built-in drivers
  ▼
initramfs/init   1. finds the system's partition: root=PARTLABEL=<name> on the command line
  │              2. opens persist READ-ONLY, copies the Wi-Fi and sensor calibration and the Bluetooth address into memory
  │              3. tells the kernel where the calibration lies
  ▼
systemd        loads the other drivers; they fetch their firmware from /usr/lib/firmware
  │            our services: watchdogs, adb-usb, screen-keys, bt-address
  ▼
LightDM        signs in the user "phone"
  ▼
Lomiri         reads /etc/deviceinfo: a phone, upright, 14 pixels per grid unit ──► home screen
```
**Two watchdogs** run all the time: the processor's (30 s) and the power chip's (60 s). `watchdogs` feeds both every 5 s. If the phone
hangs, nobody feeds them, and it restarts by itself instead of staying dead.

How the jump from one kernel to the next works is in RobustBoot's
[BOOT-MENU.md](https://github.com/srisurya97/RobustBoot/blob/main/docs/design/BOOT-MENU.md).

## 9 How RobustBoot installs the zip
1. RobustBoot sees `rootfs.img` in the zip: "this is a Linux". It shows the name from `os-release`.
2. It makes **one partition** and an entry in the boot menu.
3. It points the names `by-name/robustos` and `by-name/boot` at that partition and at a file of the menu entry. The installer believes it is writing
   the phone's boot partition; **in truth it writes a file**. Partitions the phone needs are locked in the kernel meanwhile.
4. The installer checks the phone's model and the partition's size, writes the system, **reads it back and compares checksums**, then writes `boot.img`.
5. RobustBoot puts the partition's real name into `root=PARTLABEL=` and `/etc/fstab` and grows the file system to fill the partition.

Installing over an older RobustOS-UbuntuTouch erases everything in it. Android on the phone stays.

*Not proven yet: this path with the zip as it is now. The system on the test phone was written there by an earlier script.*

## 10 The faults, in the order they came
| Seen | How it was searched | Cause | Fix | Where |
|---|---|---|---|---|
| the picture blinked | system log: one program crashed again and again and took Lomiri down with it | the on-screen keyboard is a Qt 6 program; Qt 6's Wayland part was missing | `qt6-wayland` | `packages.list` |
| no keyboard in text fields | the keyboard ran, but nobody called it | Lomiri is a Qt 5 program; only the Qt 6 side of the connection was installed | `maliit-inputcontext-qt5`, `-gtk3` | `packages.list` |
| Wi-Fi "connected", without internet | looked at the interface itself: it was not connected | the driver finds no address for the radio | one made from the serial number, the same at every start | `wlan-address`, a udev rule |
| no sound | played a tone and recorded it with the phone's microphone | nothing managed the sound devices, and nothing described the speaker's path through the chip | WirePlumber and sound profiles | `rootfs/usr/share/alsa/ucm2` |
| home screen 34 s late | compared "system ready" (16 s) with "Lomiri starts" (50 s), looked at what ran in between | trim and apt jobs loaded the storage | they run 20 minutes after the start | `*.timer.d/phone.conf` |
| Music app silent | the player started and got stuck | Qt 5's media part was missing | `libqt5multimedia5-plugins`, GStreamer | `packages.list` |
| camera app: "cannot access camera", later a sideways, squeezed picture | followed which service the app asks | the app is made for Android's camera service | another app instead of repairing this one, see below | `packages.list` |
| Lomiri ended when the camera switched | kernel log: out of memory | a 3840x2160 preview, no swap; the kernel ended the largest program, Lomiri | compressed swap in memory (zram); apps are ended before Lomiri | `zram-generator.conf`, `oom.conf`, `60-zram.conf` |
| no Bluetooth offered | asked the kernel through its management interface: a radio exists, "unconfigured" | after its start the radio has no address | the phone's own address, from `persist` | `bt-address` |
| power button without effect | the key reached the system; read what the power service `repowerd` waits for | on Ubuntu Touch `lomiri-system-compositor` tells it about keys; Ubuntu does not have that program | a small service with the same D-Bus names | `screen-keys` |
| browser hangs | attached a debugger to the hanging program: always inside Mesa's `calc_nbins` | see 10.1 | two instructions in Mesa | `fixes.sh`, `patches/` |
| sound very low | the same tone in 16 and 24 bit, heard with the microphone: 47 dB apart | see 10.2 | 16-bit samples | `60-sound-16-bit.conf` |
| camera pictures upside down | photographed with both cameras while the acceleration sensor said "upright" | both angles in the device tree were half a turn off | the right angles | kernel, `msm8940-xiaomi-santoni.dts` |
| camera app ends when the camera is switched | debugger: a failed assertion in libcamera's `processStats` | the kernel never told when a picture begins, so libcamera had no exposure noted for some of the first ones | the driver sends that event | kernel, `camss-vfe-gen1.c` |
| camera laggy, the whole phone slow with it | the kernel's swap thread at 83 % | the preview ran at the sensor's full size, 50 MB a picture | a small preview, full size only for a photo | `patches/plasma-camera.patch`, `camera.sh`; kernel, `s5k2xx.c` |
| the speaker hisses all the time | the list of what is switched on (`dapm` in debugfs): the amplifier was on with nothing playing | the device tree named a switch inside the sound chip, `HPHR`, instead of its output `HPH_R` | the right names, ugg too | kernel, both `.dts` files |
| Lomiri jerky, also with every clock at its highest | see 10.8 | it waited instead of working | one instruction in Mir | `fixes.sh` |
| apps draw three times too many pixels | Lomiri's log: a window 1238 high, its picture 2167 | the screen's scale was given to the apps a second time | scale 1; the shell's own sizes set apart | `lomiri-scale`, `fixes.sh` |
| Bluetooth missing after some starts | the service's log: it had crashed | the kernel sends short messages in between; the program expected 8 bytes and got 6 | such messages are skipped | `bt-address` |
| graphics faults in the kernel log | see 10.3 | our kernel sent a needless command after every job | not sent any more. **Tested over the cable, not in a release yet** | kernel: `a5xx_gpu.c` |
| small icons with wrong blocks | see 10.4 | a value in Mesa that is right only for a bigger chip | the right values for the Adreno 505 | `fixes.sh` |
| YouTube's icons with black blocks, still there after 10.4 | see 10.7 | the browser's engine draws small curves wrong when it draws pages on the graphics chip | pages are drawn on the processor | `/etc/environment.d/60-browser.conf` |

### 10.1 The browser that hung
A graphics chip like this one draws in **tiles**: the picture is cut into pieces that fit into its own small, fast memory (136 KiB here, 1 MiB in the
biggest of the family). Mesa works out how large a tile may be.

For smooth edges a page is drawn with 4 samples per pixel. Mesa counted those samples **twice** for the depth buffer: 4 bytes × 4 × 4 = 64 bytes per pixel
instead of 16. Then not even the smallest tile fits, and the search for one that does never ends. On chips with more memory it does fit, which is probably why nobody
noticed. The patch for Mesa itself is in `patches/`; it has not been sent to its authors yet.

### 10.2 The sound that was 47 dB too low
First suspicion: the amplifier. Its registers were compared with the maker's values: equal. Second: the volume. A filter that made it louder
helped, but it only covered the fault up. Then came the test that decided it:

| Played | Microphone heard |
|---|---|
| tone at -20 dB, 16-bit | -38.6 dB |
| the same tone, 24-bit | -85.3 dB |

8 bits are 48 dB. So 24-bit samples are read 8 bits too low somewhere between the kernel's driver and the sound processor. PipeWire had chosen 24 bits because
the driver offers them. Today PipeWire is told to use 16. The proper repair, in the kernel's driver, is still open.

### 10.3 One graphics fault for every job
The kernel log was full of `gpu fault ... iova=0 dir=WRITE`: something wrote to address 0. The way to the cause:

1. The browser was suspected, but the faults also came without it.
2. Counting lines in the log misled: always exactly 10 per test. **The log limits how often it repeats a message.**
3. The interrupt counters do not lie: **12,473 finished jobs, 12,473 faults.** One each, so it could not depend on what was drawn. It had to be
   something the kernel adds to every job.
4. In `a5xx_submit()` every job ends with "you may switch to another queue now, and write a note to address 0", where 0 is meant to say "no note".

Newer firmware skips the note; the result says that this phone's firmware does write it. With a single queue there is nothing to switch to, so the
command is now sent only when there is more than one. After the change: **8,630 jobs, 0 faults.**

### 10.4 The icons with wrong blocks
A test page with 240 small icons, loaded 8 times per setting, compared pixel by pixel:

| Setting | Wrong pixels per load |
|---|---|
| normal | 491, all 8 times |
| without the chip's own memory (`FD_MESA_DEBUG=nogmem`) | 0 |
| after the fix | 0, all 8 times |

So the fault was in the use of the chip's memory. One register (`RB_CCU_CNTL`) says where in it the caches lie. Mesa 26.2.4 gives **all chips of the family the same
number**, the right one for the Adreno 530 with 1 MiB and 4 cores. Newer Mesa has it per chip, and the same formula gives our values:

| | Mesa 26.2.4 | Adreno 505 |
|---|---|---|
| drawing in tiles | `0x7c13c080` | `0x7f03f000` |
| drawing directly | `0x10000000` | `0x04000000` |

### 10.5 The camera, and when not to repair
Lomiri's camera app was brought to life step by step, and each repair showed the next fault. The reason lay deeper: it expects Android's camera service.
So all those repairs were thrown away and apps made for libcamera were tried:

| App | Result |
|---|---|
| Lomiri's | needs Android's camera service |
| GNOME's (Snapshot) | clean picture, but limited to 1080p in its own code |
| **Plasma Camera** | full size, 13 and 5 megapixels |

Plasma Camera is not made for Lomiri, which shrinks such windows. A start entry of ours sets its scale to 1.17, the largest at which it still fits the
screen, and enlarges the font. **The lesson: ask first whether the program suits the system, then repair.**

A colour correction was tried as well and taken out again, because it turned bright spots pink with libcamera 0.7.

### 10.6 Keeping apt from undoing it
Changing a packaged file is easy; the next `apt upgrade` would simply overwrite it. `dpkg-divert` is Debian's own way around that: it notes "this file is
ours", and apt then puts the package's version beside it, as `<file>.distrib`. `fixes.sh` does this and **stops the build when the original file has changed**,
so a fix never lands blindly on a new version. Mesa is held at its version as well, because its file name contains it.
More: [HOW-IT-WORKS.md](HOW-IT-WORKS.md#what-apt-may-change-and-what-it-may-not).

### 10.7 The icons the browser itself drew wrong
YouTube's share arrow and mute sign still had black blocks after 10.4. Eight settings of Mesa and of the browser changed nothing; drawing the pages on the
processor (`--disable-gpu-rasterization`) made them right. The blocks ran row by row from a point to the icon's right edge, as if "inside" and "outside" had been mixed
up. The engine's code for small curves counts exactly that, on the processor; that the mistake is there is **likely, not proven**.

| Pages drawn on | Icons | Scrolling, frames per second |
|---|---|---|
| graphics chip | wrong | 41.5 |
| processor | right | 40.8 |

So the way around costs nothing you could see. Putting the finished pieces of a page together still happens on the graphics chip.

### 10.8 Smoothness: when a faster chip does not help
Swiping through Lomiri showed 33 pictures a second instead of 60. The usual suspects were tried first, with the same swipes made by a script each time:

| Tried | Result |
|---|---|
| no blur | nothing beyond the usual variation |
| apps kept on the fast processor cores | nothing |
| graphics chip and processor always at full clock | 39 pictures a second: still not smooth |

The last line was the clue: if full speed does not help, speed is not what is missing. So the time of a picture was measured part by part: the processor
needed about 9 ms, the graphics chip about 9 ms, and there are 16.7 ms for a picture. Each alone is fast enough. **One after the other they need 18 ms**, and a
picture that is late by one millisecond waits for the screen's next turn.

They worked one after the other because of Mir, which shows Lomiri's pictures: with one screen it waits until a picture is visible before the next may be begun.
Its source says why: less delay, on a computer that is fast enough. With two screens Mir does not wait. One instruction less, and one screen is treated the same way:
**52 pictures a second at normal clock**. The price is a delay of up to one picture, 17 ms, between the finger and the screen.

The rest came from memory. A small helper that needs 0.1 MB had 8 MB: Ubuntu's C library asks for memory in blocks of 2 MB for every program. Without them
(`/etc/tmpfiles.d/memory-blocks.conf`) **670 MB are in use after the start instead of 1200**, and swiping reaches 59 pictures a second, the screen's limit.

The browser gained from all of this: a test page scrolls at 59 pictures a second, 41 before. Two settings of its own matter as well: pages are laid out for a
screen 360 wide, like on other phones (`zoomFactor=2`), and "desktop site" stays off. With it on, YouTube sends its version for computers: the browser needed
1021 MB instead of 484, and a video had not started after 38 seconds; the phone version had played 31 seconds by then without losing a picture.

### 10.9 The modem, without risk for the phone's identity
The modem is a computer of its own with its own storage: two partitions (`modemst1`, `modemst2`) and a backup (`fsg`) that hold the IMEI and the radio's
calibration. It reads and writes them through a program on our side, `rmtfs`. Ubuntu's package lets it write the real partitions. If that goes
wrong, the phone has lost its identity. So `modem.service` copies them into memory at every start, and `rmtfs` only ever sees the copies (Ubuntu's own service is
masked). Checksums of the partitions before and after days of use are the same.

```
modem (own processor) ── QMI messages over QRTR ──► oFono ──► telepathy ──► phone, messages, SIM pages
        │  its storage: copies in memory
        └─ location service ──► qmi-gps ──► gpsd ──► gps-relay ──► Lomiri's location service ──► apps
```
oFono wants channels for data that the kernel makes only on request, and removes those it finds: `modem-channels` makes them after its start.

**Testing without a SIM:** `ofono-phonesim` (in Ubuntu) plays a modem with a SIM and a caller. With it every page can be opened, a message goes out and
comes in, and the phone rings. It cannot show the real signal or whether one hears the other.

### 10.10 GPS: four small faults in a row
| Seen | Cause | Answer |
|---|---|---|
| Lomiri expects Android's GPS driver | made for phones with Android's lower half | `qmi-gps` starts the modem's receiver and hands out its text lines; `gpsd` understands those |
| no position 15 minutes after a start | the location service connects to gpsd once; gpsd drops who is silent for 15 minutes | `gps-relay` stands between: one side stays open for good |
| positions get older and older | it reads one report in 1.2 s, several come per second | the relay passes on the newest only |
| no position again after location was off and on, or after the last app had closed | the service forgets how many apps are waiting and counts below zero | `patches/lomiri-location-service.patch` |

### 10.11 The question "may this app know your location?"
Ubuntu builds the location service without this question: every app gets the position. The program that asks, trust-store, is not in Ubuntu 26.04; the
two pages in System Settings are commented out in its package. All three are built here (`packages.sh`). What the original expects and this system does not have:

| Expected | Here | Answer |
|---|---|---|
| AppArmor in the kernel names the app that asks | not in our kernel, and Debian packages bring no profile | Lomiri starts each app in a systemd unit named after it: `/proc/<pid>/cgroup` tells |
| an app names its icon by a full path | `Icon=marble` | looked up among the system's icons |
| the user has a folder for apps of their own | not there, and the lookup gave up | it may be missing |

A switch "off" while a map was open stopped the whole service for good: it waited for itself. The newest source has the repair, so that one is built.

### 10.12 The answered call without a screen
In two of three tries an answered call ran on, but nothing was on the screen to end it with. The log: "Available channel was not approved". Two programs
work together: one rings and answers, the other holds the running call and refuses calls nobody has answered. The order came about by chance: when the
call was handed over before the news "answered" had arrived, it was refused. Now it waits up to two seconds for that news. Such a fault is called a **race**.

## 11 Testing without writing to the phone
```sh
adb -s <serial> reboot bootloader
fastboot -s <serial> boot boot.img        # "boot", not "flash"
```
The bootloader (it must be unlocked) loads the image into memory and starts it. **The image itself is not written anywhere; the next restart brings
back what was there before.** The system in the partition does run, though, and can write to its own partition.

| Trap | What happens | Way out |
|---|---|---|
| **the partition's name** | `boot.img` says `root=PARTLABEL=robustos`. RobustBoot corrects the name when it installs; over the cable nobody does. If yours is called otherwise, the start finds nothing and restarts, and **the old system comes up and looks like a success**. | change the name in a copy of the image's command line |
| **old system, new kernel** | the new start program expects the firmware in the system. In an older system it was missing: no Wi-Fi, no Bluetooth, wrong clock | bring the firmware along, or install the whole zip |
| **which kernel runs?** | the version text is the same for each build | `cat /proc/version`: compare the number after `#` and the date |

The last row matters most: **after every test start, first prove that the new kernel is the one running.**

## 12 Measuring instead of guessing
| Question | Method | Why it can be trusted |
|---|---|---|
| Is sound coming out, and how loud? | play a 1 kHz tone, record it with the phone's own microphone, measure only that frequency | noise in the room hardly counts |
| How many graphics faults? | `/proc/interrupts`: `gpu-irq` (finished jobs) against `arm-smmu-context-fault` | the counter leaves nothing out, unlike the log |
| Is the picture right? | the same page several times, `tools/screenshot.py`, compare with the most frequent picture, count different pixels | one look can miss a fault that comes and goes |
| Which setting matters? | change **one** thing at a time, always beside a run without the change | otherwise you do not know what helped |
| What does the browser do? | start it with `QTWEBENGINE_REMOTE_DEBUGGING=127.0.0.1:9222`, `adb forward tcp:9333 tcp:9222`, then ask it through Chrome's debugging protocol | gives lost video frames and frame rate as numbers |
| Which camera data is lost? | kernel log: `VFE0 rdi0 overflow` | reported by the hardware |
| Is the processor sound? | every core alone, then all together for 45 s; check each result, watch heat and clock | finds wrong results as well as slow ones |

Results of that kind, on santoni:

| Measured | Result |
|---|---|
| YouTube at 360p and 480p | no lost frames while measuring |
| YouTube at 720p, 60 frames per second | almost half of the frames lost |
| processor | no wrong result; at most 74 °C; slows down at about 73 °C |

## 13 The git flow
| Repository | Holds |
|---|---|
| [RobustOS-UbuntuTouch](https://github.com/srisurya97/RobustOS-UbuntuTouch) | the system: this repository, branch `main` |
| [RobustBoot-linux](https://github.com/srisurya97/RobustBoot-linux) | the kernel: drivers, device trees, the phones' full configurations |
| [RobustBoot](https://github.com/srisurya97/RobustBoot) | boot menu, installer, and the configuration of its own small kernel |

```
RobustBoot-linux:  robustboot-mainline-7.4 ──┬──► robustboot-mainline ──► tag
                   (daily work)              └──► robustboot-mainline-7.4-android ──► robustboot-mainline-android
RobustOS-UbuntuTouch:    main
```
Merges go in the direction of the arrows, never back, with `--no-ff`. A main branch gets only what was tried on a phone, and a tag never moves. The full rules are on the
[kernel's front page](https://github.com/srisurya97/RobustBoot-linux#git-flow).

**Never in a commit:** firmware, serial numbers, Wi-Fi names, addresses, keys, a phone's logs.

## 14 What is still open
The full list is in [WORKLOG.md](WORKLOG.md). The largest points:

| Point | State |
|---|---|
| camera data overflow: at times a green and purple picture | seen; cause not found |
| focusing the back camera | no driver entry for the focus motor, and libcamera has no autofocus for this chip |
| video in the browser | decoded by the processor; the browser's engine was built without support for this video chip |
| sleep | the phone has not gone to sleep in this system yet; it costs battery |
| light, proximity, compass | the kernel has them, the system does not use them |
| GPS | the whole way works; a position under the open sky not seen yet |
| headphones, video recording | not tried in this system |
| a real SIM | not tried: signal, messages, calls and their sound, mobile data |
| root over the cable | fine for development, not for a release |
| firmware in a published zip | no licence known that allows it |
| ugg | needs a tester; whether it accepts firmware collected from a santoni is unknown |

## 15 Glossary
| Word | Meaning |
|---|---|
| adb, fastboot | tools for the cable: adb talks to a running system, fastboot to the bootloader |
| boot image | one file with kernel, start program and command line |
| calibration | values measured at the factory for one single phone |
| command line | text the kernel is given at its start, for example where the system lies |
| device tree | description of what is connected where in a phone |
| dpkg-divert | Debian's way to keep your own version of a packaged file |
| firmware | programs for the chip's other processors (sound, Wi-Fi, video, graphics) |
| freedreno | the open driver for Qualcomm's Adreno graphics, part of Mesa |
| GMEM | the graphics chip's own small memory |
| initramfs | the small start program in the boot image; it finds the real system |
| kexec | one kernel starts the next without going through the bootloader |
| mainline | the kernel as Linus Torvalds publishes it, not a maker's copy |
| Mir, Wayland | the display server inside Lomiri, and the language apps speak with it |
| module | a driver outside the kernel, loaded when needed |
| PARTLABEL | a partition's name |
| persist | the partition with a phone's calibration and addresses; never written here |
| PPA | an extra package archive for Ubuntu |
| QMI, QRTR | the language of Qualcomm's modems, and the way it travels between the processors |
| rootfs | the whole system as one file system |
| UCM | sound profiles: which switches of the sound chip belong to which output |
| VoLTE | calls over LTE; Jio has no others |
| watchdog | a timer that restarts the phone unless it is reset in time |
| zram | swap kept compressed in memory |
