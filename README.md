# RobustOS-Linux

A Linux system for phones, first of all the Xiaomi Redmi 4X (santoni): based on Ubuntu 26.04, with the Lomiri interface from the Lomiri team's archive
(`ppa:lomiri/builds`), and the kernel of [RobustBoot-linux](https://github.com/srisurya97/RobustBoot-linux). First steps: not for daily use.

| State (santoni, one phone) | |
|---|---|
| starts in 16 s to Lomiri's home screen, app list and System Settings; touch works, keys and sensors are found | seen 2026-12-25 |
| Wi-Fi joins a WPA network and reaches the internet; on-screen keyboard | works |
| graphics | works, with faults in the kernel log (a write to address 0), open |
| sound: loudspeaker and microphone | work; headphones not tried |
| camera, Bluetooth, GPS, battery, suspend | not tried in this system |
| calls, mobile data | off: the modem's storage service would write the partitions with the phone's identity |

## Build and install
    ./build.sh <kernel folder> <RobustBoot image> <out>      # Docker on an arm64 computer
    tools/install.sh <adb serial> <out>                      # phone in RobustBoot, with a partition named "robustos"

The user is `phone`, the password `1234`: change it. adb over the cable gives a root shell to whoever holds the phone (development).
Firmware is not part of this repository or of the image: it is read from the phone's own partitions, the graphics chip's is copied
from its Android at installation.

`tools/screenshot.py` (on the phone, as root) takes a picture of the screen.

## License
What is written here is under the [GNU General Public License, version 2](LICENSE). The packages in the image keep their own licenses;
the image is put together from Ubuntu's and the Lomiri team's archives. RobustOS-Linux is not made or endorsed by Canonical, UBports or Xiaomi.

## Credits
Made by srisurya. Lomiri: UBports, the Lomiri and Debian UBports teams. Ubuntu, Mir: Canonical and their communities. Kernel: see
[RobustBoot-linux](https://github.com/srisurya97/RobustBoot-linux) (msm89x7-mainline and the Linux developers).
