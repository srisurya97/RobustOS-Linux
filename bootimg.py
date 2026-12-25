#!/usr/bin/env python3
"""bootimg.py take <image> <file in its ramdisk> <to>  |  make <Image.gz-dtb> <init> <static busybox> <out.img>
An Android boot image, header version 0: what the bootloader of these phones starts, and RobustBoot's menu."""
import gzip, hashlib, struct, sys

HDR, PS = "<8s10I16s512s32s1024s", 2048
CMD = ("console=tty0 fbcon=font:SUN12x22 loglevel=4 androidboot.hardware=qcom androidboot.bootdevice=7824900.sdhci "
       "watchdog.open_timeout=90 root=PARTLABEL=robustos rw")


def cpio_read(d):
    o = 0
    while True:
        f = [int(d[o + 6 + 8 * i:o + 14 + 8 * i], 16) for i in range(13)]
        name = d[o + 110:o + 109 + f[11]].decode()
        o = (o + 110 + f[11] + 3) & ~3
        if name == "TRAILER!!!":
            return
        yield name, d[o:o + f[6]]
        o = (o + f[6] + 3) & ~3


def cpio_write(files):
    b = bytearray()
    for i, (name, mode, body, dev) in enumerate(files + [("TRAILER!!!", 0, b"", (0, 0))]):
        n = name.encode() + b"\0"
        b += b"070701" + b"".join(b"%08x" % v for v in (i + 1, mode, 0, 0, 1, 0, len(body), 0, 0, *dev, len(n), 0)) + n
        b += b"\0" * (-len(b) % 4) + body
        b += b"\0" * (-len(b) % 4)
    return bytes(b)


def take(img, name, to):
    b = open(img, "rb").read()
    f = struct.unpack_from(HDR, b)
    assert f[0] == b"ANDROID!" and f[9] == 0, "not a boot image of header version 0"
    at = f[8] * (1 + (f[1] + f[8] - 1) // f[8])
    open(to, "wb").write(dict(cpio_read(gzip.decompress(b[at:at + f[3]])))[name])


def make(kernel, init, busybox, out):
    rd = lambda p: open(p, "rb").read()
    d, none = 0o040755, (0, 0)
    files = [(n, d, b"", none) for n in "bin dev proc sys run root".split()]
    files += [("dev/console", 0o020600, b"", (5, 1)), ("bin/busybox", 0o100755, rd(busybox), none),
              ("bin/sh", 0o120777, b"busybox", none), ("init", 0o100755, rd(init), none)]
    k, r, cmd = rd(kernel), gzip.compress(cpio_write(files), 9, mtime=0), CMD.encode()
    assert len(cmd) < 512, "the bootloader reads 511 characters"
    sha = hashlib.sha1()
    for p in (k, r, b""):
        sha.update(p + struct.pack("<I", len(p)))
    pad = lambda x: x + b"\0" * (-len(x) % PS)
    h = struct.pack(HDR, b"ANDROID!", len(k), 0x80008000, len(r), 0x81000000, 0, 0, 0x80000100, PS, 0, 0, b"RobustOS-Linux", cmd, sha.digest(), b"")
    open(out, "wb").write(pad(h) + pad(k) + pad(r))
    print(f"boot.img: {(len(k) + len(r)) >> 20} MiB")


{"take": take, "make": make}[sys.argv[1]](*sys.argv[2:])
