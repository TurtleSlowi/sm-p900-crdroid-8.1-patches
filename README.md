# SM-P900 (`v1awifi`) — crDroid 4.7.2 (Android 8.1.0) Open-Source Patches & Apps

All user-space patches, init/sleep scripts, HAL/OMX/Camera/Gralloc/SurfaceFlinger fixes, and the full source code of the built-in **S-Pen Only** app used in **crDroid 4.7.2 Optimized** for the **Samsung Galaxy Note Pro 12.2 (SM-P900 / `v1awifi`)**.

- **XDA Thread:** [crDroid 4.7.2 Optimized for SM-P900](https://xdaforums.com/t/rom-unofficial-8-1-0-p900-v1awifi-crdroid-4-7-2-optimized-for-samsung-galaxy-note-pro-12-2-standard-android-go.4815079/)
- **Kernel Source (GPLv2):** [TurtleSlowi/android_kernel_samsung_exynos5420](https://github.com/TurtleSlowi/android_kernel_samsung_exynos5420/tree/lineage-15.1) (`lineageos_v1awifi_defconfig`)
- **Maintainer:** TurtleSlowi

## Repository Structure

### `apps/SPenOnly/` — Built-in "S-Pen Only" App (Update v1.1)
Full source code of `/system/app/SPenOnly/SPenOnly.apk` (~14 KB, **zero Android permissions** — no network, storage, or location access):
- `AndroidManifest.xml` — Declares launcher toggle + Quick Settings tile (`BIND_QUICK_SETTINGS_TILE`) with zero runtime permissions.
- `src/com/turtleslowi/spenonly/TouchController.java` — Toggles `/sys/class/sec/tsp/input/enabled` (Atmel MXT1664S finger touch) and `/sys/class/sec/sec_touchkey/touchkey_enabled` (capacitive keys) while keeping Wacom S-Pen (`sec_e-pen`) 100% active.
- `src/com/turtleslowi/spenonly/ToggleActivity.java` — Translucent one-tap launcher toggle.
- `src/com/turtleslowi/spenonly/SPenTileService.java` — Android Oreo Quick Settings Tile.
- `disablepen.svg` + `build_spenonly.sh` — Vector icon and reproducible AOSP build script.

### `rootdir/` — Init, Sleep Manager & Hardware Configs
- `samsung_hw_fix.rc` — Hardware permissions (Wi-Fi, BT, Sensors, Backlight, IR, GPS, MFC/OMX, S-Pen Only sysfs), Cortex-A15 / Mali-T628 / ZSWAP / I/O / TCP tuning, Mali-T628 WebView/Chromium `--disable-gpu-rasterization` SVG fix, S-Pen docked power saving (`epen_saving_mode=1`), and crDroid `show_battery_percent` 60 FPS SystemUI CPU leak guard.
- `screen_sleep_opt.sh` — Zero-polling event-driven sleep manager (`power_screen_state`): drops CPU to Cortex-A7 250 MHz, releases MIF/INT/Mali floors (enabling Exynos `C3` LPA power-down), triggers Deep Doze after 20s, and restores full Cortex-A15/Mali performance + finger-touch anti-lockout failsafe on screen wake.
- `sec_e-pen.idc` — Direct touchscreen S-Pen IDC configuration.
- `gpsd_wrapper.sh` & `android.hardware.gnss@1.0-service.rc` — Broadcom `gpsd` + `libdmitry.so` wrapper and GNSS HIDL service.
- `vendor_manifest.xml` — Complete Oreo HIDL manifest (IR, GNSS, Light, Vibrator, Audio, Power, Sensors, OMX, Gralloc, Wi-Fi, Bluetooth).

### `patches/` & `apply_all_patches.sh` — Source-Level Build Patches
- `01_camera_and_services.sh` & `02_camera_ion_fix.sh` — Oreo HIDL `CameraDevice.cpp` null/handle guards, `CameraService.cpp` legacy metadata pre-cache, and ION-backed `camera_memory_t` shim in `ExynosCameraHWInterface.cpp`.
- `03_network_policy_fix.sh` — `NetworkPolicyManagerService.java` boot latch fix.
- `04_gralloc_and_omx_video.sh` & `05_gralloc_nocache.sh` — `gralloc` `mapper.cpp` Oreo HIDL stack-canary fix, `Exynos_OSAL_Android.cpp` safe buffer import/lock, H.264 Level 4.2, and `ION_FLAG_CACHED` artifact fix.
- `06_surfaceflinger_hwc1.sh` — `SurfaceFlinger_hwc1.cpp` sync/screenshot fix.
- `07_kernel_mali_and_defconfig.sh`, `08_kernel_spen_palm_rejection.sh`, `09_kernel_spen_gpu_boost.sh`, `10_kernel_input_booster.sh` — Kernel patch scripts (already committed to the GPLv2 kernel repo above).

## Transparency & AI Disclosure
This project was engineered, compiled, and tested directly on real SM-P900 hardware by **TurtleSlowi**, with the assistance of **Antigravity (Google DeepMind's agentic AI coding assistant, powered by Gemini)** for log diagnosis, kernel/HAL/OMX/display debugging, performance tuning, and the `S-Pen Only` companion app.

## License & Mandatory Attribution
- **Original work (`apps/SPenOnly/`, `rootdir/`, `apply_all_patches.sh`):** Licensed under the **GNU General Public License v3.0 (GPL-3.0)** — see [LICENSE](LICENSE) and [NOTICE](NOTICE).
- **Mandatory Attribution & AI Disclosure (GPLv3 Section 7(b) / Apache 2.0 Section 4(d)):** Anyone using, forking, modifying, or bundling code/scripts from this repository **must** preserve [NOTICE](NOTICE), credit **TurtleSlowi** with a link to this repository, and retain the **AI-assisted development disclosure** crediting Antigravity (Google DeepMind / Gemini).
- **Upstream patch licenses:** Kernel patches (`patches/07`–`10`) remain under **GPLv2**; AOSP/LineageOS HAL & framework patches (`patches/01`–`06`) remain under **Apache License 2.0** (both also require preserving author copyright and attribution).
