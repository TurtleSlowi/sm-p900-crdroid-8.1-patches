#!/bin/bash
set -e

K=/mnt/source/crdroid/kernel/samsung/exynos5420
OUT_K=/mnt/out/crdroid/target/product/v1awifi/obj/KERNEL_OBJ
CROSS=/mnt/source/crdroid/prebuilts/gcc/linux-x86/arm/arm-eabi-4.8/bin/arm-eabi-
MKBOOTIMG=/mnt/out/crdroid/host/linux-x86/bin/mkbootimg

python3 - << 'PYEOF'
# 1. wacom_i2c.c: set INPUT_PROP_DIRECT so Android treats S-Pen as direct on-screen digitizer
p1 = "/mnt/source/crdroid/kernel/samsung/exynos5420/drivers/input/wacom/wacom_i2c.c"
s1 = open(p1).read()
if "INPUT_PROP_DIRECT" not in s1:
    t = "\t__set_bit(ABS_X, input_dev->absbit);"
    assert t in s1, "wacom_i2c.c ABS_X not found"
    s1 = s1.replace(t, "\t__set_bit(INPUT_PROP_DIRECT, input_dev->propbit);\n" + t, 1)
    open(p1, "w").write(s1)
    print("Patched wacom_i2c.c: INPUT_PROP_DIRECT")
else:
    print("wacom_i2c.c already has INPUT_PROP_DIRECT")

# 2. wacom_i2c_func.c: export wacom_is_pen_active() for kernel hardware palm rejection
p2 = "/mnt/source/crdroid/kernel/samsung/exynos5420/drivers/input/wacom/wacom_i2c_func.c"
s2 = open(p2).read()
if "wacom_is_pen_active" not in s2:
    helper = """
#include <linux/jiffies.h>
static atomic_t g_wacom_pen_active = ATOMIC_INIT(0);
static unsigned long g_wacom_last_pen_jiffies = 0;

bool wacom_is_pen_active(void)
{
\tif (atomic_read(&g_wacom_pen_active))
\t\treturn true;
\tif (g_wacom_last_pen_jiffies &&
\t    time_before(jiffies, g_wacom_last_pen_jiffies + msecs_to_jiffies(250)))
\t\treturn true;
\treturn false;
}
EXPORT_SYMBOL(wacom_is_pen_active);
"""
    anchor = '#include "wacom_i2c_coord_table.h"'
    assert anchor in s2, "wacom_i2c_func.c anchor not found"
    s2 = s2.replace(anchor, anchor + "\n" + helper, 1)

    # Mark active when pen_prox = 1 (and refresh jiffies on every pen coordinate packet)
    t_prox1 = "\t\t\twac_i2c->pen_prox = 1;"
    assert t_prox1 in s2, "pen_prox = 1 not found"
    s2 = s2.replace(t_prox1, "\t\t\twac_i2c->pen_prox = 1;\n\t\t\tatomic_set(&g_wacom_pen_active, 1);\n\t\t\tg_wacom_last_pen_jiffies = jiffies;", 1)

    # Also refresh last_pen_jiffies on every active data[0] & 0x80 packet
    t_side = "\t\twac_i2c->side_pressed = stylus;"
    assert t_side in s2, "side_pressed = stylus not found"
    s2 = s2.replace(t_side, "\t\twac_i2c->side_pressed = stylus;\n\t\tg_wacom_last_pen_jiffies = jiffies;", 1)

    # Mark inactive (with 250ms grace via jiffies) on pen_prox = 0 in both forced_release and wacom_i2c_coord
    s2 = s2.replace("\twac_i2c->pen_prox = 0;",
                    "\twac_i2c->pen_prox = 0;\n\tatomic_set(&g_wacom_pen_active, 0);\n\tg_wacom_last_pen_jiffies = jiffies;")
    open(p2, "w").write(s2)
    print("Patched wacom_i2c_func.c: wacom_is_pen_active()")
else:
    print("wacom_i2c_func.c already has wacom_is_pen_active()")

# 3. mxts.c: suppress capacitive palm/finger touches & touchkeys while S-Pen is hovering/writing
p3 = "/mnt/source/crdroid/kernel/samsung/exynos5420/drivers/input/touchscreen/mxts.c"
s3 = open(p3).read()
if "wacom_is_pen_active" not in s3:
    t_rep = "static void mxt_report_input_data(struct mxt_data *data)\n{"
    assert t_rep in s3, "mxt_report_input_data not found"
    s3 = s3.replace(t_rep, "extern bool wacom_is_pen_active(void);\n\n" + t_rep, 1)

    t_loop = "\tfor (i = 0; i < MXT_MAX_FINGER; i++) {\n\t\tif (data->fingers[i].state == MXT_STATE_INACTIVE)\n\t\t\tcontinue;\n\n\t\tinput_mt_slot(data->input_dev, i);"
    assert t_loop in s3, "mxts finger loop not found"
    palm_block = """\tif (wacom_is_pen_active()) {
\t\tfor (i = 0; i < MXT_MAX_FINGER; i++) {
\t\t\tif (data->fingers[i].state == MXT_STATE_INACTIVE)
\t\t\t\tcontinue;
\t\t\tdata->fingers[i].z = 0;
\t\t\tdata->fingers[i].state = MXT_STATE_RELEASE;
\t\t}
\t}

"""
    s3 = s3.replace(t_loop, palm_block + t_loop, 1)

    # Also block accidental capacitive Back/Recents touchkey presses while S-Pen is active
    t_key = "\t/* single key configuration*/\n\tif (input_status) { /* press */"
    assert t_key in s3, "mxts touchkey press not found"
    s3 = s3.replace(t_key, "\t/* Block accidental palm hits on capacitive keys while S-Pen is active */\n\tif (input_status && wacom_is_pen_active())\n\t\treturn;\n\n" + t_key, 1)

    open(p3, "w").write(s3)
    print("Patched mxts.c: hardware palm & touchkey rejection during S-Pen")
else:
    print("mxts.c already has wacom_is_pen_active")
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
print("REPACKED_SPEN_OK:", os.path.getsize(dst))
PYEOF
