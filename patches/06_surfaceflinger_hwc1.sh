#!/bin/bash
export LC_ALL=C
export OUT_DIR=/mnt/out/crdroid
cd /mnt/source/crdroid

python3 -c '
p = "frameworks/native/services/surfaceflinger/SurfaceFlinger_hwc1.cpp"
s = open(p).read()
s = s.replace("\n                        getRenderEngine().finish();", "")
s = s.replace("if (!DEBUG_SCREENSHOTS) {", "if (!DEBUG_SCREENSHOTS && hasSyncFramework) {", 1)
open(p, "w").write(s)
print("PATCHED SurfaceFlinger_hwc1.cpp cleanly")
'

source build/envsetup.sh
breakfast v1awifi
m libsurfaceflinger surfaceflinger
cp /mnt/out/crdroid/target/product/v1awifi/system/lib/libsurfaceflinger.so /media/sf_EWE/libsurfaceflinger_fix.so
