# How Ubuntu with Lomiri runs on this phone

Everything except the kernel (that is [RobustBoot-linux](https://github.com/srisurya97/RobustBoot-linux), Linux 7.4 with the phone's drivers).
There is no Android part in this system: no Halium, no libhybris, no Android kernel or service. Lomiri is the interface of Ubuntu Touch;
here it runs on an ordinary Ubuntu, as it would on a laptop.

## What is stacked on what
| Layer | What it is here |
|---|---|
| boot menu | RobustBoot starts `boot.img` (kernel + a small start program) from its menu |
| start program | `initramfs/init`: finds the system's partition, reads this phone's calibration, hands over to systemd |
| system | Ubuntu 26.04 for arm64, from Ubuntu's archive |
| interface | Lomiri, from the Lomiri team's archive `ppa:lomiri/builds` |
| graphics | Mesa's freedreno driver for the Adreno 505, Mir as the display server inside Lomiri |
| sound, camera | PipeWire with WirePlumber; libcamera for the cameras |
| network | NetworkManager, wpa_supplicant |

## Step by step
1. **The base system** (`inside.sh`, `packages.list`). `mmdebstrap` installs Ubuntu into a folder, on an arm64 computer in Docker, with exactly the
   packages listed. Both archives stay set up, so `apt` works on the phone as on any Ubuntu.
2. **The kernel's modules and the makers' firmware** go to `/usr/lib/modules` and `/usr/lib/firmware`. The firmware runs on the chip's own small
   processors (sound and sensors, Wi-Fi and Bluetooth, video) and on the graphics chip.
3. **The image**: the folder becomes one ext4 file, `rootfs.img`; kernel, device trees of both phones and the start program become `boot.img`.
4. **The first seconds** (`initramfs/init`). The partition's name comes from the kernel command line (`root=PARTLABEL=`), which RobustBoot sets. From
   `persist` it copies the Wi-Fi and sensor calibration and the Bluetooth address into memory: read only, never written.
5. **The phone's description** (`/etc/deviceinfo/devices/*.yaml`): a phone, upright, 14 pixels per grid unit. Without it Lomiri starts
   as on a desktop monitor, with tiny text.
6. **The login** (`/etc/lightdm`): LightDM signs the user `phone` in and starts Lomiri.
7. **The zip** (`zip.py`, `installer/`): RobustBoot makes a partition, the zip's installer writes the image, reads it back and compares it.

## What did not work at first, and why
| Seen | Cause | What was done |
|---|---|---|
| the picture blinked | the on-screen keyboard crashed again and again: it is a Qt 6 program and Qt 6's Wayland part was missing | `qt6-wayland` |
| no keyboard in text fields | Lomiri's programs are Qt 5 and lacked the piece that calls the keyboard | `maliit-inputcontext-qt5`, `-gtk3` |
| Wi-Fi without an address | the driver finds none on this phone | `wlan-address`: one made from the serial number, the same at every start |
| no sound | no session manager for PipeWire, and nothing that describes the phone's speaker path | `wireplumber`; sound profiles in `/usr/share/alsa/ucm2` (the speaker is on another output in each phone) |
| sound very low | the sound chip's driver offers 24-bit samples and plays them 8 bits too low, 47 dB (measured with the phone's microphone) | 16-bit samples: `/etc/wireplumber/wireplumber.conf.d/60-sound-16-bit.conf` |
| Music app silent | the part of Qt 5 that plays media was not installed | `libqt5multimedia5-plugins` and GStreamer's plugins |
| Lomiri's Camera app: "cannot access camera", then a sideways and squeezed picture | it is made for phones with Android's camera service, which tells it how a sensor is mounted | Plasma Mobile's camera app instead (`plasma-camera`), made for libcamera: full-size photos, nothing to repair. A start entry of our own sets its size |
| Lomiri ended while a camera ran | a 3840x2160 preview used up the memory, there was no swap, and the kernel ended the largest program | compressed swap in memory (zram), and apps are ended before Lomiri |
| power button without effect | on Ubuntu Touch `lomiri-system-compositor` tells the power service of the button and switches the screen; Ubuntu does not have it ([Lomiri issue 57](https://salsa.debian.org/ubports-team/lomiri/-/issues/57)) | `screen-keys`, a small service that does the same |
| browser hangs on most pages | a fault in Mesa: for smoothed edges it counts a depth buffer's samples twice; the Adreno 505's 136 KiB never fit that, and the search for a layout has no end | `patches/mesa-freedreno-msaa-depth.patch`, made in the library by `fixes.sh` |
| one graphics fault in the kernel log for every drawing job | after each job the kernel let the chip change to another queue, with address 0 for "write nothing"; the Adreno 505's firmware writes there all the same | kernel: not sent when there is one queue |
| small icons with wrong blocks, now and then | Mesa placed the chip's caches where the larger Adreno 530 has them | the values of newer Mesa for this chip, `fixes.sh` |
| YouTube's icons with black blocks | the browser's engine draws small curves wrong when it draws pages on the graphics chip; on the processor they are right, and scrolling is as fast | `/etc/environment.d/60-browser.conf` |
| Lomiri jerky at any clock speed | Mir waited until a picture was visible before the next was begun: processor and graphics chip worked one after the other | one instruction in Mir's graphics part, `fixes.sh` |
| apps drew three times too many pixels | the screen's scale reached them twice | scale 1 (`/usr/local/lib/lomiri-scale`), the shell's own sizes set in `ShellScreen.qml` |
| camera preview used up the memory | the app asked for the sensor's full size | our build of the app, `camera.sh` |
| Terminal's settings cut off | the window was wider than the screen | `fixes.sh` |
| Bluetooth not offered | the radio has no address after its start, so Linux leaves it unused | `bt-address`: the phone's own, from `persist` |
| 15 s longer to the home screen | housekeeping jobs (trim, apt) ran while Lomiri was loading | they start 20 minutes later |

## What apt may change, and what it may not
`apt` updates Ubuntu's and Lomiri's packages as on any Ubuntu. What was made for this phone stays as it is:

| Ours | Why apt leaves it alone |
|---|---|
| kernel, modules, firmware, sound profiles | no package owns these files; a new kernel comes with a new zip |
| services and settings (`rootfs/`) | the same |
| Mesa (`mesa-libgallium`) | held at this version (`apt-mark hold`), because every version brings its own file; until Mesa has the correction |
| Mir's graphics part (`mir-platform-graphics-gbm-kms23`) | held as well: the fix belongs to exactly this version |
| our versions of packaged files (`fixes.sh`) | `dpkg-divert`: apt puts the package's version beside ours, as `<file>.distrib` |

`dpkg-divert --list | grep local` shows the last kind on the phone. When a package's new version repairs the fault itself, the line in `fixes.sh` can go.
