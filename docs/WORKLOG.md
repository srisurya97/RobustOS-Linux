# What was done

Tried on one phone, the Xiaomi Redmi 4X (santoni). The Redmi Note 5A Prime (ugg) is in the zip and not tried yet.

## Works
| Part | What was needed |
|---|---|
| start from RobustBoot's menu | `boot.img` with a start program of our own; the partition's name from the command line |
| Lomiri with touch, on-screen keyboard, all 12 apps opened and looked at | phone description, Qt 6 Wayland part, keyboard modules |
| Wi-Fi | address from the serial number, calibration from `persist` |
| graphics | firmware in the zip; two faults corrected, one in the kernel, one in Mesa |
| loudspeaker, microphone, Music app | WirePlumber, sound profiles for both phones, GStreamer's plugins |
| cameras: a smooth preview (26 and 30 pictures a second), photos in full size | `plasma-camera` with our patch (`camera.sh`) on libcamera; angles, the event at the start of a picture and a small mode in the kernel |
| smooth Lomiri: 59 pictures a second while swiping, 33 before | Mir does not wait for the screen; apps draw at the screen's size (`fixes.sh`, `lomiri-scale`); no 2 MB memory blocks |
| the first start asks for a password or code | no password in the image, and `/etc/pam.d/passwd`: Lomiri's assistant skips that page when a password exists, and Ubuntu's rule refuses the first one without a word |
| calendar, weather, documents (PDF), video player, e-mail, Telegram, two-factor codes, scanner, cloud sync, online accounts | from apt (`packages.list`); the ear trainer is left out: its package holds a file of the scanner's |
| video files are decoded by the video chip | the video player finds `v4l2h264dec` by itself |
| the app list shows no desktop programs | `/usr/local/share/applications` |
| memory after the start: 670 MB, 1200 before | `/etc/tmpfiles.d/memory-blocks.conf` |
| browser: scrolls at 59 pictures a second, pages laid out for a phone | the same three, and its settings in `/etc/skel` |
| no hiss from the speaker | the amplifier is on only while something plays (device tree) |
| Bluetooth: on, finds devices | `bt-address` |
| battery level, turning sensor, status bar | nothing |
| `apt` update, install, remove, reinstall | our versions of packaged files are kept by `dpkg-divert` |
| power button, screen off and on, lock screen | `screen-keys` |
| browser | a hang and wrong icons corrected; scrolls with 41 frames a second; YouTube loses no frames at 360p and 480p |
| memory | compressed swap; Lomiri is the last to be ended |
| start: 40 s from the menu to the home screen, before 55 s | housekeeping jobs moved to 20 minutes after the start |

| modem: starts by itself, finds the networks around, both SIM slots seen | `modem.service`: its storage is served from copies in memory, the partitions with the phone's identity are never written; oFono instead of ModemManager |
| SIM, messages, calls: pages, sending, receiving, ringing, answering, holding | `modem-channels`, `ofono-account`; tried with `ofono-phonesim`, a simulated SIM. 5 answered calls of 5 show their screen (`patches/lomiri-telephony-service.patch`) |
| GPS: receiver to map app (Marble Maps) | `qmi-gps`, gpsd, `gps-relay`; the receiver is on only while an app wants a position |
| location permission, its switch per app, location off and on | `packages.sh`: trust-store, location service, settings |
| `sudo` without a question while no password is set | `/etc/pam.d/sudo`: Ubuntu's new sudo refuses an empty password |

## Install zip
- one file with system, kernel and the makers' firmware for santoni and ugg; nothing is copied from the phone's Android
- `os-release` in the zip: RobustBoot shows which system it is
- the installer writes, reads back, compares; the phone's own boot partition is not touched
- installed on santoni with RobustBoot 0.6.3 beside LineageOS and an older copy of this system, 5 minutes; it starts to the setup
  assistant with modem, Wi-Fi, sound, graphics and cameras found. It starts from RobustBoot with Linux 7.4 and with Android's 4.19 kernel
- kernel: [RobustBoot-linux](https://github.com/srisurya97/RobustBoot-linux) commit `2319e3eac`

## Open
| Part | State |
|---|---|
| apps draw at twice the size and are scaled down | Lomiri 0.6.2 announces a scale of 1.75 as 2 to apps; costs speed. Its newer source changes this |
| light, proximity and compass sensors | the drivers are there, `iio-sensor-proxy` does not offer them |
| focusing | the back camera's focus motor has no driver entry in the kernel yet, and libcamera no focusing for this chip |
| camera colours | dark pictures are lightened now; a colour matrix still turns bright spots pink with libcamera 0.7, and single pixels are coloured wrongly |
| YouTube | video is decoded by the processor; the browser's engine was built without support for the phone's video chip; 720p at 60 frames loses almost half of them |
| headphones, video recording, vibration, suspend | not tried in this system |
| GPS | no position under the open sky seen yet in this system |
| a real SIM | signal, messages, calls, mobile data not tried; the sound of a call has no path set up yet; Jio has no calls without VoLTE, which is missing |
| permission for camera and microphone | no app asks: only the location service does |
| location permission is a question, not a wall | without AppArmor profiles for the apps, a program that means harm can go around it |
| large copies over the cable (adb) | break off now and then |
| the fault in Mesa | not reported to its authors yet |
| ugg | needs a tester; its cameras are not in the kernel |
