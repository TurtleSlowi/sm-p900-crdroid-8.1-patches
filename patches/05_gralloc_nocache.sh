#!/bin/bash
set -e
export LC_ALL=C
export OUT_DIR=/mnt/out/crdroid
export PATH=/usr/local/bin:$PATH

cd /mnt/source/crdroid

python3 - << 'EOF'
gpath = "/mnt/source/crdroid/hardware/samsung_slsi-cm/exynos5420/gralloc/gralloc.cpp"
with open(gpath, "r") as f:
    src = f.read()

old_line = "    if( (usage & GRALLOC_USAGE_SW_READ_MASK) == GRALLOC_USAGE_SW_READ_OFTEN )\n        ion_flags = ION_FLAG_CACHED | ION_FLAG_CACHED_NEEDS_SYNC | ION_FLAG_PRESERVE_KMAP;"
new_line = "    // Disabled ION_FLAG_CACHED to prevent 64-byte cacheline horizontal artifacts on Exynos 5420\n    if( 0 && (usage & GRALLOC_USAGE_SW_READ_MASK) == GRALLOC_USAGE_SW_READ_OFTEN )\n        ion_flags = ION_FLAG_CACHED | ION_FLAG_CACHED_NEEDS_SYNC | ION_FLAG_PRESERVE_KMAP;"

if "Disabled ION_FLAG_CACHED" not in src:
    assert old_line in src, "old_line not found in gralloc.cpp"
    src = src.replace(old_line, new_line, 1)
    with open(gpath, "w") as f:
        f.write(src)
print("Patched gralloc.cpp")
EOF

source build/envsetup.sh
lunch lineage_v1awifi-userdebug
mmm hardware/samsung_slsi-cm/exynos5420/gralloc -j8
cp -f /mnt/out/crdroid/target/product/v1awifi/system/vendor/lib/hw/gralloc.exynos5.so /media/sf_EWE/gralloc.exynos5_nocache.so
ls -la /media/sf_EWE/gralloc.exynos5_nocache.so
