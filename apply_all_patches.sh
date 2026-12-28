#!/bin/bash
# Master patch runner for crDroid 4.7.2 (Android 8.1.0) on Samsung Galaxy Note Pro 12.2 (SM-P900 / v1awifi)
# Maintainer: TurtleSlowi
# Note: Adjust SRC_DIR / OUT_DIR inside individual scripts if your AOSP tree is not at /mnt/source/crdroid.
set -e

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

echo "=== [1/8] Applying Camera HIDL + CameraService + Framework patches ==="
bash "$SCRIPT_DIR/patches/01_camera_and_services.sh"
bash "$SCRIPT_DIR/patches/02_camera_ion_fix.sh"
bash "$SCRIPT_DIR/patches/03_network_policy_fix.sh"

echo "=== [2/8] Applying Gralloc + Exynos OMX HW Video patches ==="
bash "$SCRIPT_DIR/patches/05_gralloc_nocache.sh"
bash "$SCRIPT_DIR/patches/04_gralloc_and_omx_video.sh"

echo "=== [3/8] Applying SurfaceFlinger HWC1 patch ==="
bash "$SCRIPT_DIR/patches/06_surfaceflinger_hwc1.sh"

echo "=== [4/8] Applying Kernel Mali-T628 + Defconfig + eDP PSR-off patches ==="
bash "$SCRIPT_DIR/patches/07_kernel_mali_and_defconfig.sh"

echo "=== [5/8] Applying Kernel S-Pen Palm Rejection + GPU Hover Boost + Input Booster ==="
bash "$SCRIPT_DIR/patches/08_kernel_spen_palm_rejection.sh"
bash "$SCRIPT_DIR/patches/09_kernel_spen_gpu_boost.sh"
bash "$SCRIPT_DIR/patches/10_kernel_input_booster.sh"

echo "=== [6/8] Building S-Pen Only system app (zero permissions) ==="
bash "$SCRIPT_DIR/apps/SPenOnly/build_spenonly.sh"

echo "=== [7/8] Rootdir & Config files to include in /system & /vendor ==="
echo "  - rootdir/samsung_hw_fix.rc             -> /system/etc/init/samsung_hw_fix.rc"
echo "  - rootdir/screen_sleep_opt.sh           -> /system/bin/screen_sleep_opt.sh"
echo "  - rootdir/sec_e-pen.idc                 -> /system/usr/idc/sec_e-pen.idc"
echo "  - rootdir/gpsd_wrapper.sh               -> /system/bin/gpsd"
echo "  - rootdir/android.hardware.gnss@1.0-service.rc -> /vendor/etc/init/android.hardware.gnss@1.0-service.rc"
echo "  - rootdir/vendor_manifest.xml           -> /vendor/manifest.xml"

echo "=== [8/8] All patches applied successfully! ==="
