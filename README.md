# Lomiri on Linux 7.4 for the Xiaomi Redmi 4X

A Linux system for phones with Qualcomm's MSM8937 family: Ubuntu 26.04, the Lomiri interface from the Lomiri team's archive
(`ppa:lomiri/builds`), and the kernel of [RobustBoot-linux](https://github.com/srisurya97/RobustBoot-linux). First steps: not for daily use.

| State (santoni, one phone) | |
|---|---|
| starts in 16 s to Lomiri's first screens; touch, keys and sensors are found | seen 2026-12-25 |
| Wi-Fi finds networks | seen; joining not tried |
| graphics | works, with faults in the kernel log (a write to address 0), open |
| sound, camera, Bluetooth, GPS, battery, suspend | not tried in this system |
| calls, mobile data | off: the modem's storage service would write the partitions with the phone's identity |

## Build and install
    ./build.sh <kernel folder> <RobustBoot image> <out>      # Docker on an arm64 computer
    tools/install.sh <adb serial> <out>                      # phone in RobustBoot, with a partition named "lomiri"

The user is `phone`, the password `1234`: change it. adb over the cable gives a root shell to whoever holds the phone (development).
Firmware is not part of this repository or of the image: it is read from the phone's own partitions, the graphics chip's is copied
from its Android at installation.
