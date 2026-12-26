# RobustOS-UbuntuTouch

Ubuntu Touch, packed by RobustOS: RobustOS is the packaging (build scripts, kernel, installer), inside it is Ubuntu with its own names. For the Xiaomi Redmi 4X (santoni) and Redmi Note 5A Prime (ugg): Ubuntu 26.04 with the Lomiri interface from the Lomiri team's archive
(`ppa:lomiri/builds`), and the kernel of [RobustBoot-linux](https://github.com/srisurya97/RobustBoot-linux). First steps: not for daily use.

| State (santoni, one phone) | |
|---|---|
| starts to Lomiri's home screen; touch, keys, on-screen keyboard, Terminal, System Settings | works |
| Wi-Fi joins a WPA network and reaches the internet | works |
| graphics | works |
| sound: loudspeaker, microphone, Music app | works; headphones not tried |
| camera: Plasma Mobile's camera app with our patch, front and back | smooth preview, photos in 13 and 5 megapixels; video and focusing not tried |
| Bluetooth | switches on and finds devices; connecting not tried |
| browser | works; YouTube smooth up to 480p, the processor decodes |
| `apt` | works |
| battery level | shown |
| modem | starts, finds the networks around (LTE). SIM, calls and messages: every screen tried with a simulated SIM; **with a real SIM, sound of calls and mobile data not tried** |
| GPS | the way from the receiver to the map app works; a real position under the open sky not seen yet |
| location permission | asked once per app; changed in System Settings, Security & Privacy |
| suspend | not tried in this system |

The Redmi Note 5A Prime (ugg) is in the same zip and has **not been tried yet**; its cameras are not in the kernel.

## Install
With [RobustBoot](https://github.com/srisurya97/RobustBoot) 0.6.3 or newer: Install, choose `RobustOS-UbuntuTouch-<version>.zip`, choose where it goes. It gets a
partition and a line in the boot menu of its own; the Android on the phone stays.

The first start asks for language, Wi-Fi, time zone, name and a password or code (the user's name in the Terminal is `phone`). adb over the cable gives a root shell to whoever holds the phone
(development).

## Build
    tools/firmware.sh <adb serial> <firmware folder>                               # once, from a phone in RobustBoot or with this system
    ./build.sh <kernel folder> <RobustBoot image> <firmware folder> <out folder>   # Docker on an arm64 computer

The makers' firmware (sound, sensors, Wi-Fi, video, graphics) belongs to Qualcomm and Xiaomi: it is in the zip, not in this repository, and
not under the license below. What the factory measured for one phone (Wi-Fi and sensor calibration) is read from that phone at every start, and only read.

`fixes.sh` holds our versions of packaged files, each with its reason; apt does not replace them. `packages.sh` builds the four packages that need a change in
their source, `camera.sh` the camera app; what the patches in `patches/` do is written at the top of both.
The whole way, from the sources to the home screen, to understand and repeat: [docs/FROM-ZERO.md](docs/FROM-ZERO.md).
How it is put together, and what did not work at first: [docs/HOW-IT-WORKS.md](docs/HOW-IT-WORKS.md). What was done so far: [docs/WORKLOG.md](docs/WORKLOG.md).

`tools/screenshot.py` (on the phone, as root) takes a picture of the screen.

## License
What is written here is under the [GNU General Public License, version 2](LICENSE). The packages in the image keep their own licenses, the firmware its makers' terms;
the image is put together from Ubuntu's and the Lomiri team's archives. RobustOS-UbuntuTouch is not made or endorsed by Canonical, UBports or Xiaomi.

## Credits
Made by srisurya. Lomiri: UBports, the Lomiri and Debian UBports teams. Ubuntu, Mir: Canonical and their communities. Kernel: see
[RobustBoot-linux](https://github.com/srisurya97/RobustBoot-linux) (msm89x7-mainline and the Linux developers).
