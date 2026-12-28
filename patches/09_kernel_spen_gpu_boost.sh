#!/bin/bash
set -e

K=/mnt/source/crdroid/kernel/samsung/exynos5420
OUT_K=/mnt/out/crdroid/target/product/v1awifi/obj/KERNEL_OBJ
CROSS=/mnt/source/crdroid/prebuilts/gcc/linux-x86/arm/arm-eabi-4.8/bin/arm-eabi-
MKBOOTIMG=/mnt/out/crdroid/host/linux-x86/bin/mkbootimg

python3 - << 'PYEOF'
# 1. gpu_dvfs_api.c: export mali_spen_boost(bool enable) using BOOST_LOCK -> 533 MHz
p1 = "/mnt/source/crdroid/kernel/samsung/exynos5420/drivers/gpu/arm/t6xx/r7p0/platform/exynos/gpu_dvfs_api.c"
s1 = open(p1).read()
if "mali_spen_boost" not in s1:
    helper = """
void mali_spen_boost(bool enable)
{
\tif (!pkbdev || !pkbdev->platform_context)
\t\treturn;
\tif (enable)
\t\tgpu_dvfs_clock_lock(GPU_DVFS_MIN_LOCK, BOOST_LOCK, 533);
\telse
\t\tgpu_dvfs_clock_lock(GPU_DVFS_MIN_UNLOCK, BOOST_LOCK, 0);
}
EXPORT_SYMBOL(mali_spen_boost);
"""
    s1 = s1 + "\n" + helper
    open(p1, "w").write(s1)
    print("Patched gpu_dvfs_api.c: exported mali_spen_boost()")

# 2. gpu_exynos5420.c: raise GPU_RUNTIME_PM_DELAY_TIME from 100 -> 250ms so GPU stays warm between strokes
p2 = "/mnt/source/crdroid/kernel/samsung/exynos5420/drivers/gpu/arm/t6xx/r7p0/platform/exynos/gpu_exynos5420.c"
s2 = open(p2).read()
if "{GPU_RUNTIME_PM_DELAY_TIME, 100}," in s2:
    s2 = s2.replace("{GPU_RUNTIME_PM_DELAY_TIME, 100},", "{GPU_RUNTIME_PM_DELAY_TIME, 250},", 1)
    open(p2, "w").write(s2)
    print("Patched gpu_exynos5420.c: GPU_RUNTIME_PM_DELAY_TIME=250ms")

# 3. wacom_i2c_func.c:
#    - trigger mali_spen_boost(true) on pen hover/touch (0->1) and mali_spen_boost(false) on leave (1->0)
#    - reduce aveStrength from 2 -> 1 (cuts coordinate moving-average lag in half!)
#    - disable boxfilt hover lag
p3 = "/mnt/source/crdroid/kernel/samsung/exynos5420/drivers/input/wacom/wacom_i2c_func.c"
s3 = open(p3).read()
if "mali_spen_boost" not in s3:
    anchor = "EXPORT_SYMBOL(wacom_is_pen_active);"
    assert anchor in s3, "wacom anchor not found"
    add = """
extern void mali_spen_boost(bool enable);
static bool g_wacom_gpu_boosted = false;
static void wacom_set_gpu_boost(bool enable)
{
\tif (g_wacom_gpu_boosted != enable) {
\t\tg_wacom_gpu_boosted = enable;
\t\tmali_spen_boost(enable);
\t}
}
"""
    s3 = s3.replace(anchor, anchor + "\n" + add, 1)

    t_on = "\t\t\tatomic_set(&g_wacom_pen_active, 1);"
    assert t_on in s3, "pen_active 1 not found"
    s3 = s3.replace(t_on, t_on + "\n\t\t\twacom_set_gpu_boost(true);", 1)

    s3 = s3.replace("atomic_set(&g_wacom_pen_active, 0);",
                    "atomic_set(&g_wacom_pen_active, 0);\n\twacom_set_gpu_boost(false);")

    # Lighten averaging (aveStrength 2 -> 1) and disable boxfilt
    s3 = s3.replace("int aveStrength = 2;", "int aveStrength = 1;")
    s3 = s3.replace("if (pressure == 0)\n\t\t\tboxfilt(&x, &y, height, rdy);",
                    "if (0 && pressure == 0)\n\t\t\tboxfilt(&x, &y, height, rdy);")

    open(p3, "w").write(s3)
    print("Patched wacom_i2c_func.c: instant 533MHz GPU boost + low-latency aveStrength=1")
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
print("REPACKED_SPEN_GPU_OK:", os.path.getsize(dst))
PYEOF
