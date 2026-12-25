#!/usr/bin/env python3
"""On the phone, as root: screenshot.py <out.ppm>. The picture the display shows now, whatever program drew it (DRM GETFB2)."""
import ctypes, fcntl, glob, mmap, os, struct, sys
W = lambda n, s: 0xC0000000 | s << 16 | 0x64 << 8 | n
for card in sorted(glob.glob("/dev/dri/card*")):
    fd = os.open(card, os.O_RDWR)
    try:
        fcntl.ioctl(fd, 0x4010640D, struct.pack("QQ", 2, 1))   # all planes
        b = bytearray(struct.pack("QII", 0, 0, 0)); fcntl.ioctl(fd, W(0xB5, 16), b)
        n = struct.unpack("QII", b)[1]
        ids = (ctypes.c_uint32 * n)(); b = bytearray(struct.pack("QII", ctypes.addressof(ids), n, 0)); fcntl.ioctl(fd, W(0xB5, 16), b)
    except OSError:
        continue
    best = None
    for p in ids:
        b = bytearray(struct.pack("6IQ", p, 0, 0, 0, 0, 0, 0)); fcntl.ioctl(fd, W(0xB6, 32), b)
        _, crtc, fb = struct.unpack("3I", b[:12])
        if not fb: continue
        g = bytearray(104); struct.pack_into("I", g, 0, fb); fcntl.ioctl(fd, W(0xCE, 104), g)
        _, w, h, fmt, flags = struct.unpack("5I", g[:20]); hd = struct.unpack("4I", g[20:36]); pi = struct.unpack("4I", g[36:52]); of = struct.unpack("4I", g[52:68]); mod = struct.unpack("4Q", g[72:104])
        if not best or w * h > best[0] * best[1]: best = (w, h, fmt, hd[0], pi[0], of[0], mod[0])
    if not best: continue
    w, h, fmt, handle, pitch, off, mod = best
    b = bytearray(struct.pack("IIi", handle, 2, -1)); fcntl.ioctl(fd, W(0x2D, 12), b); dfd = struct.unpack("IIi", b)[2]
    m = mmap.mmap(dfd, off + pitch * h, mmap.MAP_SHARED, mmap.PROT_READ); f4 = struct.pack("I", fmt).decode()
    print(f"{w}x{h} {f4} modifier {mod:#x}", file=sys.stderr)
    r, bl = (2, 0) if f4 in ("XR24", "AR24") else (0, 2)
    with open(sys.argv[1], "wb") as o:
        o.write(b"P6 %d %d 255\n" % (w, h))
        for y in range(h):
            l = m[off + y * pitch:off + y * pitch + w * 4]; q = bytearray(w * 3); q[0::3] = l[r::4]; q[1::3] = l[1::4]; q[2::3] = l[bl::4]; o.write(q)
    break
