#!/bin/bash
set -e
export LC_ALL=C
export OUT_DIR=/mnt/out/crdroid
export PATH=/usr/local/bin:$PATH

cd /mnt/source/crdroid

python3 - << 'EOF'
path = "/mnt/source/crdroid/frameworks/base/services/core/java/com/android/server/net/NetworkPolicyManagerService.java"
with open(path, "r") as f:
    src = f.read()

old = """            if (!isBandwidthControlEnabled()) {
                Slog.w(TAG, "bandwidth controls disabled, unable to enforce policy");
                return;
            }"""
new = """            if (!isBandwidthControlEnabled()) {
                Slog.w(TAG, "bandwidth controls disabled, unable to enforce policy");
                initCompleteSignal.countDown();
                return;
            }"""

if "bandwidth controls disabled, unable to enforce policy\");\n                initCompleteSignal.countDown();" not in src:
    assert old in src, "target not found in NetworkPolicyManagerService.java"
    src = src.replace(old, new, 1)
    with open(path, "w") as f:
        f.write(src)
print("Patched NetworkPolicyManagerService.java")
EOF

source build/envsetup.sh
lunch lineage_v1awifi-userdebug
mmm frameworks/base/services -j8
cp -f /mnt/out/crdroid/target/product/v1awifi/system/framework/services.jar /media/sf_EWE/services_fix.jar
ls -la /media/sf_EWE/services_fix.jar
