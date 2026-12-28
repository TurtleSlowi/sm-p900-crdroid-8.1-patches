#!/bin/bash
set -e

K=/mnt/source/crdroid/kernel/samsung/exynos5420
OUT_K=/mnt/out/crdroid/target/product/v1awifi/obj/KERNEL_OBJ
CROSS=/mnt/source/crdroid/prebuilts/gcc/linux-x86/arm/arm-eabi-4.8/bin/arm-eabi-
MKBOOTIMG=/mnt/out/crdroid/host/linux-x86/bin/mkbootimg

echo "=== 1. Patching Mali-T628 DVFS & Governor ==="
python3 - << 'PYEOF'
# 1a. gpu_exynos5420.c
p = "/mnt/source/crdroid/kernel/samsung/exynos5420/drivers/gpu/arm/t6xx/r7p0/platform/exynos/gpu_exynos5420.c"
with open(p, "r") as f:
    s = f.read()

old_tbl1 = """\t{533, 1037500, 0, 99, 100, 1, 0, 800000, 400000, 1200000, CPU_MAX},
\t{480, 1000000, 0, 98, 100, 1, 0, 800000, 400000,  650000, CPU_MAX},
\t{420,  962500, 0, 78,  99, 1, 0, 800000, 400000,  250000, CPU_MAX},
\t{350,  912500, 0, 70,  90, 1, 0, 667000, 333000,  250000, CPU_MAX},
\t{266,  862500, 0, 60,  90, 1, 0, 400000, 222000,  250000, CPU_MAX},
#ifdef CONFIG_SUPPORT_WQXGA
\t{177,  812500, 0,  0,  90, 1, 0, 160000,  83000,  250000, CPU_MAX},"""

new_tbl1 = """\t{533, 1037500, 0, 65, 100, 3, 0, 800000, 400000, 1400000, CPU_MAX},
\t{480, 1000000, 0, 52,  75, 3, 0, 800000, 400000, 1200000, CPU_MAX},
\t{420,  962500, 0, 42,  65, 2, 0, 800000, 400000, 1000000, CPU_MAX},
\t{350,  912500, 0, 30,  55, 2, 0, 667000, 333000,  800000, CPU_MAX},
\t{266,  862500, 0, 18,  45, 2, 0, 533000, 333000,  800000, CPU_MAX},
#ifdef CONFIG_SUPPORT_WQXGA
\t{177,  812500, 0,  0,  35, 1, 0, 400000, 222000,  800000, CPU_MAX},"""

old_tbl2 = """\t{533, 1037500, 0, 99, 100, 1, 0, 800000, 400000, 1200000, CPU_MAX, 1300000},
\t{480, 1000000, 0, 98, 100, 1, 0, 800000, 400000,  650000, CPU_MAX, 1300000},
\t{420,  962500, 0, 78,  99, 1, 0, 800000, 400000,  250000, CPU_MAX, 500000},
\t{350,  912500, 0, 70,  90, 1, 0, 667000, 333000,  250000, CPU_MAX, 500000},
\t{266,  862500, 0, 60,  90, 1, 0, 400000, 222000,  250000, CPU_MAX, 500000},
#ifdef CONFIG_SUPPORT_WQXGA
\t{177,  812500, 0,  0,  90, 1, 0, 160000,  83000,  250000, CPU_MAX, 500000},"""

new_tbl2 = """\t{533, 1037500, 0, 65, 100, 3, 0, 800000, 400000, 1400000, CPU_MAX, 1500000},
\t{480, 1000000, 0, 52,  75, 3, 0, 800000, 400000, 1200000, CPU_MAX, 1300000},
\t{420,  962500, 0, 42,  65, 2, 0, 800000, 400000, 1000000, CPU_MAX, 1000000},
\t{350,  912500, 0, 30,  55, 2, 0, 667000, 333000,  800000, CPU_MAX,  800000},
\t{266,  862500, 0, 18,  45, 2, 0, 533000, 333000,  800000, CPU_MAX,  800000},
#ifdef CONFIG_SUPPORT_WQXGA
\t{177,  812500, 0,  0,  35, 1, 0, 400000, 222000,  800000, CPU_MAX,  800000},"""

if old_tbl1 in s:
    s = s.replace(old_tbl1, new_tbl1, 1)
if old_tbl2 in s:
    s = s.replace(old_tbl2, new_tbl2, 1)

replacements = [
    ("{GPU_MAX_CLOCK, 480},", "{GPU_MAX_CLOCK, 533},"),
    ("{GPU_MAX_CLOCK_LIMIT, 480},", "{GPU_MAX_CLOCK_LIMIT, 533},"),
    ("{GPU_DVFS_START_CLOCK, 266},", "{GPU_DVFS_START_CLOCK, 350},"),
    ("{GPU_GOVERNOR_TYPE, G3D_DVFS_GOVERNOR_DEFAULT},", "{GPU_GOVERNOR_TYPE, G3D_DVFS_GOVERNOR_INTERACTIVE},"),
    ("{GPU_GOVERNOR_START_CLOCK_DEFAULT, 266},", "{GPU_GOVERNOR_START_CLOCK_DEFAULT, 350},"),
    ("{GPU_GOVERNOR_START_CLOCK_INTERACTIVE, 266},", "{GPU_GOVERNOR_START_CLOCK_INTERACTIVE, 350},"),
    ("{GPU_GOVERNOR_INTERACTIVE_HIGHSPEED_CLOCK, 420},", "{GPU_GOVERNOR_INTERACTIVE_HIGHSPEED_CLOCK, 533},"),
    ("{GPU_GOVERNOR_INTERACTIVE_HIGHSPEED_LOAD, 95},", "{GPU_GOVERNOR_INTERACTIVE_HIGHSPEED_LOAD, 50},"),
    ("{GPU_TEMP_THROTTLING1, 420},", "{GPU_TEMP_THROTTLING1, 480},"),
    ("{GPU_TEMP_THROTTLING2, 350},", "{GPU_TEMP_THROTTLING2, 420},"),
    ("{GPU_TEMP_THROTTLING3, 266},", "{GPU_TEMP_THROTTLING3, 350},"),
    ("{GPU_TEMP_THROTTLING4, 160},", "{GPU_TEMP_THROTTLING4, 266},"),
    ("{GPU_TEMP_TRIPPING, 160},", "{GPU_TEMP_TRIPPING, 177},"),
    ("{GPU_RUNTIME_PM_DELAY_TIME, 50},", "{GPU_RUNTIME_PM_DELAY_TIME, 100},"),
    ("{GPU_DVFS_POLLING_TIME, 100},", "{GPU_DVFS_POLLING_TIME, 25},"),
]
for old, new in replacements:
    if old in s:
        s = s.replace(old, new, 1)

with open(p, "w") as f:
    f.write(s)

# 1b. gpu_dvfs_governor.c: allow highspeed_level == 0 (533 MHz!)
p2 = "/mnt/source/crdroid/kernel/samsung/exynos5420/drivers/gpu/arm/t6xx/r7p0/platform/exynos/gpu_dvfs_governor.c"
with open(p2, "r") as f:
    s2 = f.read()
s2 = s2.replace("if ((highspeed_level > 0) && (platform->step > highspeed_level)",
                "if ((highspeed_level >= 0) && (platform->step > highspeed_level)")
with open(p2, "w") as f:
    f.write(s2)

# 1c. gpu_custom_interface.c: allow polling_speed down to 20ms
p3 = "/mnt/source/crdroid/kernel/samsung/exynos5420/drivers/gpu/arm/t6xx/r7p0/platform/exynos/gpu_custom_interface.c"
with open(p3, "r") as f:
    s3 = f.read()
s3 = s3.replace("if ((polling_speed < 100) || (polling_speed > 1000))",
                "if ((polling_speed < 20) || (polling_speed > 1000))")
with open(p3, "w") as f:
    f.write(s3)

# 1d. lineageos_v1awifi_defconfig: disable heavy debug overhead, set deadline default, enable qtaguid
dc = "/mnt/source/crdroid/kernel/samsung/exynos5420/arch/arm/configs/lineageos_v1awifi_defconfig"
with open(dc, "r") as f:
    lines = f.readlines()

disable_opts = {
    "CONFIG_DEBUG_PREEMPT",
    "CONFIG_DEBUG_SPINLOCK",
    "CONFIG_DEBUG_RT_MUTEXES",
    "CONFIG_DEBUG_PI_LIST",
    "CONFIG_DEBUG_ATOMIC_SLEEP",
    "CONFIG_DEBUG_LIST",
    "CONFIG_DEBUG_RODATA_TEST",
    "CONFIG_S5P_DP_PSR",
    "CONFIG_DEFAULT_CFQ",
    "CONFIG_SEC_DEBUG_SCHED_LOG",
    "CONFIG_SEC_DEBUG_SCHED_LOG_NONCACHED",
    "CONFIG_SEC_DEBUG_AUXILIARY_LOG",
    "CONFIG_SEC_DEBUG_TSP_LOG",
    "CONFIG_SEC_DEBUG_LIST_PANIC",
}
enable_opts = {
    "CONFIG_DEFAULT_DEADLINE": "y",
    "CONFIG_DEFAULT_IOSCHED": '"deadline"',
    "CONFIG_NETFILTER_XT_MATCH_SOCKET": "y",
    "CONFIG_NETFILTER_XT_MATCH_QTAGUID": "y",
}

seen = set()
out_lines = []
for line in lines:
    stripped = line.strip()
    matched = False
    for opt in disable_opts:
        if stripped == f"{opt}=y" or stripped == f"# {opt} is not set":
            out_lines.append(f"# {opt} is not set\n")
            seen.add(opt)
            matched = True
            break
    if matched:
        continue
    for opt, val in enable_opts.items():
        if stripped.startswith(f"{opt}=") or stripped == f"# {opt} is not set":
            out_lines.append(f"{opt}={val}\n")
            seen.add(opt)
            matched = True
            break
    if not matched:
        out_lines.append(line)

for opt, val in enable_opts.items():
    if opt not in seen:
        out_lines.append(f"{opt}={val}\n")

with open(dc, "w") as f:
    f.writelines(out_lines)

print("KERNEL PATCHES APPLIED")
PYEOF

echo "=== 2. Configuring & Building Kernel ==="
export LC_ALL=C
mkdir -p "$OUT_K"
make -C "$K" O="$OUT_K" ARCH=arm CROSS_COMPILE="$CROSS" lineageos_v1awifi_defconfig
make -C "$K" O="$OUT_K" ARCH=arm CROSS_COMPILE="$CROSS" oldnoconfig 2>/dev/null || yes "" | make -C "$K" O="$OUT_K" ARCH=arm CROSS_COMPILE="$CROSS" oldconfig >/dev/null
make -C "$K" O="$OUT_K" ARCH=arm CROSS_COMPILE="$CROSS" zImage -j8

echo "=== 3. Verifying Built Config ==="
grep -E "DEBUG_PREEMPT|DEBUG_SPINLOCK|DEBUG_ATOMIC_SLEEP|DEBUG_LIST|MALI_SYSTRACE|S5P_DP_PSR|ZSWAP|VNSWAP|DEFAULT_IOSCHED|QTAGUID" "$OUT_K/.config"

echo "=== 4. Repacking boot_opt.img from boot_nopsr.img ramdisk ==="
python3 - << 'PYEOF'
import struct, subprocess, os

src = "/media/sf_EWE/boot_nopsr.img"
zimg = "/mnt/out/crdroid/target/product/v1awifi/obj/KERNEL_OBJ/arch/arm/boot/zImage"
dst = "/media/sf_EWE/boot_opt.img"
mkbootimg = "/mnt/out/crdroid/host/linux-x86/bin/mkbootimg"

with open(src, "rb") as f:
    data = f.read()

magic, ksz, kaddr, rsz, raddr, ssz, saddr, taddr, psz, _, _, name, cmd = struct.unpack("<8s10I16s512s", data[:608])
assert magic == b"ANDROID!", f"Bad magic: {magic}"

def align(x, p):
    return ((x + p - 1) // p) * p

k_off = psz
r_off = k_off + align(ksz, psz)
ramdisk = data[r_off : r_off + rsz]
ramdisk_path = "/tmp/ramdisk_opt.gz"
with open(ramdisk_path, "wb") as f:
    f.write(ramdisk)

base = kaddr - 0x8000
cmdline = cmd.split(b"\x00")[0].decode("ascii")
print(f"Repacking: base={hex(base)} kaddr={hex(kaddr)} raddr={hex(raddr)} taddr={hex(taddr)} psz={psz}")
print(f"Old zImage={ksz}, New zImage={os.path.getsize(zimg)}, Ramdisk={rsz}")
print(f"Cmdline: {cmdline}")

args = [
    mkbootimg,
    "--kernel", zimg,
    "--ramdisk", ramdisk_path,
    "--cmdline", cmdline,
    "--base", hex(base),
    "--pagesize", str(psz),
    "--kernel_offset", hex(kaddr - base),
    "--ramdisk_offset", hex(raddr - base),
    "--tags_offset", hex(taddr - base),
    "-o", dst,
]
if ssz > 0:
    s_off = r_off + align(rsz, psz)
    sec_path = "/tmp/second_opt.img"
    with open(sec_path, "wb") as f:
        f.write(data[s_off : s_off + ssz])
    args += ["--second", sec_path, "--second_offset", hex(saddr - base)]

subprocess.check_call(args)
out_sz = os.path.getsize(dst)
print(f"Created {dst}: {out_sz} bytes (limit 8388608)")
assert out_sz <= 8388608, "boot_opt.img exceeds partition size!"
PYEOF
echo "=== DONE ==="
