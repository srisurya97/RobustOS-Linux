"""zip.py <rootfs.img> <boot.img> <update-binary> <os-release> <version> <out.zip>: the installer zip"""
import hashlib, os, sys, zipfile
rootfs, boot, script, osr, version, out = sys.argv[1:]
size = os.path.getsize(rootfs)
assert size % (1 << 20) == 0 and size < 1 << 32
h = hashlib.sha256()
with open(rootfs, "rb") as f:
    while b := f.read(1 << 20): h.update(b)
s = open(script).read()
for k, v in {"MIB": size >> 20, "SHA": h.hexdigest(), "VERSION": version}.items():
    assert f"@{k}@" in s; s = s.replace(f"@{k}@", str(v))
D = (2026, 1, 1, 0, 0, 0)
def info(n, m=0o644):
    i = zipfile.ZipInfo(n, D); i.external_attr = m << 16; i.compress_type = zipfile.ZIP_DEFLATED; return i
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED, compresslevel=6) as z:
    z.writestr(info("META-INF/com/google/android/update-binary", 0o755), s)
    z.writestr(info("META-INF/com/google/android/updater-script"), """# update-binary is a shell script and does the work. These lines say what it writes where: recoveries read them.
package_extract_file("rootfs.img", "/dev/block/by-name/robustos");
package_extract_file("boot.img", "/dev/block/by-name/boot");
""")
    z.writestr(info("os-release"), open(osr).read())   # which system this is: RobustBoot shows it
    z.writestr(info("boot.img"), open(boot, "rb").read())
    i = info("rootfs.img"); i.file_size = size
    with z.open(i, "w") as w, open(rootfs, "rb") as f:
        while b := f.read(1 << 22): w.write(b)
print(out, os.path.getsize(out) >> 20, "MiB")
