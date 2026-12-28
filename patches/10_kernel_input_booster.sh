#!/bin/bash
set -e

K=/mnt/source/crdroid/kernel/samsung/exynos5420
OUT_K=/mnt/out/crdroid/target/product/v1awifi/obj/KERNEL_OBJ
CROSS=/mnt/source/crdroid/prebuilts/gcc/linux-x86/arm/arm-eabi-4.8/bin/arm-eabi-
MKBOOTIMG=/mnt/out/crdroid/host/linux-x86/bin/mkbootimg

python3 - << 'PYEOF'
# 1. board-vienna-input.c: upgrade Touch/Pen/Key booster tables to full A15 + 800MHz MIF + 400MHz INT
p1 = "/mnt/source/crdroid/kernel/samsung/exynos5420/arch/arm/mach-exynos/board-vienna-input.c"
s1 = open(p1).read()

reps1 = [
    ("[BOOSTER_LEVEL1] = BOOSTER_DVFS_FREQ(650000,\t400000,\t111000),",
     "[BOOSTER_LEVEL1] = BOOSTER_DVFS_FREQ(1700000,\t800000,\t400000),"),
    ("[BOOSTER_LEVEL1] = BOOSTER_DVFS_FREQ(1600000,\t667000,\t333000),",
     "[BOOSTER_LEVEL1] = BOOSTER_DVFS_FREQ(1900000,\t800000,\t400000),"),
    ("[BOOSTER_LEVEL2] = BOOSTER_DVFS_FREQ(650000,\t400000,\t111000),",
     "[BOOSTER_LEVEL2] = BOOSTER_DVFS_FREQ(1600000,\t800000,\t400000),"),
    ("[BOOSTER_LEVEL3] = BOOSTER_DVFS_FREQ(650000,\t667000,\t333000),",
     "[BOOSTER_LEVEL3] = BOOSTER_DVFS_FREQ(1700000,\t800000,\t400000),"),
]
for old, new in reps1:
    s1 = s1.replace(old, new)
open(p1, "w").write(s1)
print("Patched board-vienna-input.c input booster tables!")

# 2. input_booster.h: longer high-speed hold for smooth scroll flings
p2 = "/mnt/source/crdroid/kernel/samsung/exynos5420/include/linux/input/input_booster.h"
s2 = open(p2).read()
s2 = s2.replace("#define BOOSTER_DEFAULT_ON_TIME\t\t500", "#define BOOSTER_DEFAULT_ON_TIME\t\t600")
s2 = s2.replace("#define BOOSTER_DEFAULT_OFF_TIME\t500", "#define BOOSTER_DEFAULT_OFF_TIME\t700")
s2 = s2.replace("#define BOOSTER_DEFAULT_CHG_TIME\t130", "#define BOOSTER_DEFAULT_CHG_TIME\t250")
open(p2, "w").write(s2)
print("Patched input_booster.h durations!")
PYEOF

export LC_ALL=C
make -C "$K" O="$OUT_K" ARCH=arm CROSS_COMPILE="$CROSS" zImage -j8

python3 - << 'PYEOF'
import struct, subprocess, os
src = "/media/sf_EWE/boot_nopsr.img"
zimg = "/mnt/out/crdroid/target/product/v1awifi/obj/KERNEL_OBJ/arch/arm/boot/zImage"
dst = "/media/sf_EWE/boot_opt.img"
mkbootimg = "/mnt/out/crdroid/host/linux-x86/bin/mkbootimg"
data = open(src, "rb").read()
magic, ksz, kaddr, rsz, raddr, ssz, saddr, taddr, psz, _, _, name, cmd = struct.unpack("<8s10I16s512s", data[:576])
align = lambda x, p: ((x + p - 1) // p) * p
r_off = psz + align(ksz, psz)
open("/tmp/ramdisk_opt.gz", "wb").write(data[r_off:r_off+rsz])
base = kaddr - 0x8000
cmdline = cmd.split(b"\x00")[0].decode("ascii")
args = [mkbootimg, "--kernel", zimg, "--ramdisk", "/tmp/ramdisk_opt.gz", "--cmdline", cmdline, "--base", hex(base), "--pagesize", str(psz), "--kernel_offset", hex(kaddr-base), "--ramdisk_offset", hex(raddr-base), "--tags_offset", hex(taddr-base), "-o", dst]
subprocess.check_call(args)
print("REPACKED_BOOST_OK:", os.path.getsize(dst))
PYEOF
