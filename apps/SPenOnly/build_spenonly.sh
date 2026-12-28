#!/bin/bash
set -e

WORK=/tmp/spenonly_build
rm -rf "$WORK"
mkdir -p "$WORK/src/com/turtleslowi/spenonly" \
         "$WORK/res/drawable" \
         "$WORK/res/mipmap-anydpi-v26" \
         "$WORK/res/mipmap-xxhdpi" \
         "$WORK/res/values" \
         "$WORK/obj" "$WORK/gen"

AAPT=/mnt/out/crdroid/host/linux-x86/bin/aapt
DX=/mnt/source/crdroid/prebuilts/sdk/tools/dx
ANDROID_JAR=/mnt/source/crdroid/prebuilts/sdk/27/android.jar
SIGNAPK=/mnt/out/crdroid/host/linux-x86/framework/signapk.jar
CERT=/mnt/source/crdroid/build/target/product/security/platform.x509.pem
KEY=/mnt/source/crdroid/build/target/product/security/platform.pk8

# Extract SVG path data cleanly from /media/sf_EWE/disablepen.svg
SVG_PATH=$(python3 -c '
import re
s = open("/media/sf_EWE/disablepen.svg").read()
m = re.search(r"d=\"([^\"]+)\"", s)
assert m, "No path found in SVG"
print(m.group(1))
')

cat > "$WORK/AndroidManifest.xml" << 'EOF'
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    package="com.turtleslowi.spenonly"
    android:versionCode="1"
    android:versionName="1.0">

    <uses-sdk android:minSdkVersion="26" android:targetSdkVersion="27" />

    <application
        android:label="S-Pen Only"
        android:icon="@mipmap/ic_launcher"
        android:roundIcon="@mipmap/ic_launcher"
        android:allowBackup="false">

        <activity
            android:name=".ToggleActivity"
            android:label="S-Pen Only"
            android:theme="@android:style/Theme.Translucent.NoTitleBar"
            android:excludeFromRecents="true"
            android:noHistory="true"
            android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>

        <service
            android:name=".SPenTileService"
            android:label="S-Pen Only"
            android:icon="@drawable/ic_qs_spen_only"
            android:permission="android.permission.BIND_QUICK_SETTINGS_TILE"
            android:exported="true">
            <intent-filter>
                <action android:name="android.service.quicksettings.action.QS_TILE" />
            </intent-filter>
        </service>

    </application>
</manifest>
EOF

# Quick Settings monochrome white VectorDrawable (24x24)
cat > "$WORK/res/drawable/ic_qs_spen_only.xml" << EOF
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="24dp"
    android:height="24dp"
    android:viewportWidth="24"
    android:viewportHeight="24">
    <path
        android:fillColor="#FFFFFFFF"
        android:pathData="$SVG_PATH" />
</vector>
EOF

# Adaptive launcher icon background & foreground (108x108 safe zone)
cat > "$WORK/res/drawable/ic_launcher_bg.xml" << 'EOF'
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
    <path
        android:fillColor="#FF1565C0"
        android:pathData="M0,0h108v108h-108z" />
</vector>
EOF

cat > "$WORK/res/drawable/ic_launcher_fg.xml" << EOF
<?xml version="1.0" encoding="utf-8"?>
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
    <group
        android:translateX="24"
        android:translateY="24"
        android:scaleX="2.5"
        android:scaleY="2.5">
        <path
            android:fillColor="#FFFFFFFF"
            android:pathData="$SVG_PATH" />
    </group>
</vector>
EOF

cat > "$WORK/res/mipmap-anydpi-v26/ic_launcher.xml" << 'EOF'
<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@drawable/ic_launcher_bg" />
    <foreground android:drawable="@drawable/ic_launcher_fg" />
</adaptive-icon>
EOF

# Also generate a crisp 144x144 PNG fallback in mipmap-xxhdpi just in case
python3 - << 'PYEOF'
import subprocess, os
out_png = "/tmp/spenonly_build/res/mipmap-xxhdpi/ic_launcher.png"
# Try rsvg-convert or inkscape or cairosvg; otherwise draw a clean blue badge PNG with PIL or pure zlib
svg_raw = open("/media/sf_EWE/disablepen.svg").read()
import re
m = re.search(r'd="([^"]+)"', svg_raw)
path_d = m.group(1)
badge_svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="144" height="144" viewBox="0 0 144 144">
  <circle cx="72" cy="72" r="68" fill="#1565C0"/>
  <g transform="translate(30,30) scale(3.5)">
    <path fill="#FFFFFF" d="{path_d}"/>
  </g>
</svg>'''
open("/tmp/badge.svg", "w").write(badge_svg)
rendered = False
for cmd in [
    ["rsvg-convert", "-w", "144", "-h", "144", "/tmp/badge.svg", "-o", out_png],
    ["inkscape", "/tmp/badge.svg", "--export-png=" + out_png, "-w", "144", "-h", "144"],
    ["convert", "-background", "none", "/tmp/badge.svg", "-resize", "144x144", out_png],
]:
    try:
        subprocess.check_call(cmd, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        if os.path.exists(out_png) and os.path.getsize(out_png) > 100:
            rendered = True
            print("Rendered PNG with", cmd[0])
            break
    except Exception:
        pass
if not rendered:
    # Minimal valid 48x48 blue circle PNG fallback (Oreo 8.1 uses mipmap-anydpi-v26/ic_launcher.xml adaptive vector!)
    import struct, zlib
    w, h = 48, 48
    rows = []
    for y in range(h):
        row = bytearray([0])
        for x in range(w):
            dx, dy = x - 23.5, y - 23.5
            if dx*dx + dy*dy <= 22*22:
                row.extend([0x15, 0x65, 0xC0, 0xFF])
            else:
                row.extend([0, 0, 0, 0])
        rows.append(bytes(row))
    def chunk(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(b"".join(rows))) + chunk(b"IEND", b"")
    open(out_png, "wb").write(png)
    print("Created fallback PNG (Oreo uses adaptive vector ic_launcher.xml)")
PYEOF

cat > "$WORK/src/com/turtleslowi/spenonly/TouchController.java" << 'EOF'
package com.turtleslowi.spenonly;

import android.content.ComponentName;
import android.content.Context;
import android.service.quicksettings.TileService;
import android.widget.Toast;

import java.io.BufferedReader;
import java.io.FileReader;
import java.io.FileWriter;

public final class TouchController {
    private static final String TSP_ENABLED = "/sys/class/sec/tsp/input/enabled";
    private static final String TOUCHKEY_ENABLED = "/sys/class/sec/sec_touchkey/touchkey_enabled";

    private TouchController() {}

    public static boolean isSPenOnlyActive() {
        BufferedReader br = null;
        try {
            br = new BufferedReader(new FileReader(TSP_ENABLED));
            String line = br.readLine();
            return line != null && "0".equals(line.trim());
        } catch (Exception e) {
            return false;
        } finally {
            if (br != null) {
                try { br.close(); } catch (Exception ignored) {}
            }
        }
    }

    private static boolean writeSysfs(String path, String value) {
        FileWriter fw = null;
        try {
            fw = new FileWriter(path);
            fw.write(value);
            fw.flush();
            return true;
        } catch (Exception e) {
            return false;
        } finally {
            if (fw != null) {
                try { fw.close(); } catch (Exception ignored) {}
            }
        }
    }

    public static boolean setSPenOnly(Context ctx, boolean enable) {
        String val = enable ? "0" : "1";
        boolean ok = writeSysfs(TSP_ENABLED, val);
        writeSysfs(TOUCHKEY_ENABLED, val);
        if (!ok) {
            // Fallback via su if sysfs permissions were reset
            try {
                Process p = Runtime.getRuntime().exec(new String[]{
                    "su", "-c",
                    "echo " + val + " > " + TSP_ENABLED + "; echo " + val + " > " + TOUCHKEY_ENABLED
                });
                p.waitFor();
                ok = (p.exitValue() == 0);
            } catch (Exception ignored) {}
        }
        try {
            TileService.requestListeningState(ctx, new ComponentName(ctx, SPenTileService.class));
        } catch (Exception ignored) {}
        return ok;
    }

    public static boolean toggle(Context ctx) {
        boolean targetSPenOnly = !isSPenOnlyActive();
        boolean ok = setSPenOnly(ctx, targetSPenOnly);
        String msg;
        if (!ok) {
            msg = "S-Pen Only: Failed to access touchscreen driver";
        } else if (targetSPenOnly) {
            msg = "S-Pen Only: ON (Finger touch disabled)";
        } else {
            msg = "S-Pen Only: OFF (Finger touch enabled)";
        }
        Toast.makeText(ctx.getApplicationContext(), msg, Toast.LENGTH_SHORT).show();
        return targetSPenOnly;
    }
}
EOF

cat > "$WORK/src/com/turtleslowi/spenonly/ToggleActivity.java" << 'EOF'
package com.turtleslowi.spenonly;

import android.app.Activity;
import android.os.Bundle;

public class ToggleActivity extends Activity {
    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        TouchController.toggle(this);
        finish();
    }
}
EOF

cat > "$WORK/src/com/turtleslowi/spenonly/SPenTileService.java" << 'EOF'
package com.turtleslowi.spenonly;

import android.service.quicksettings.Tile;
import android.service.quicksettings.TileService;

public class SPenTileService extends TileService {
    @Override
    public void onStartListening() {
        super.onStartListening();
        updateTileState(TouchController.isSPenOnlyActive());
    }

    @Override
    public void onClick() {
        super.onClick();
        boolean active = TouchController.toggle(this);
        updateTileState(active);
    }

    private void updateTileState(boolean sPenOnlyActive) {
        Tile tile = getQsTile();
        if (tile == null) return;
        tile.setState(sPenOnlyActive ? Tile.STATE_ACTIVE : Tile.STATE_INACTIVE);
        tile.setLabel(sPenOnlyActive ? "S-Pen Only: ON" : "S-Pen Only");
        tile.updateTile();
    }
}
EOF

# 1. Generate R.java & package resources
"$AAPT" package -f -m -J "$WORK/gen" -M "$WORK/AndroidManifest.xml" -S "$WORK/res" -I "$ANDROID_JAR"

# 2. Compile Java sources (target 1.8)
javac -source 1.8 -target 1.8 -classpath "$ANDROID_JAR" -d "$WORK/obj" \
    "$WORK/gen/com/turtleslowi/spenonly/R.java" \
    "$WORK/src/com/turtleslowi/spenonly/TouchController.java" \
    "$WORK/src/com/turtleslowi/spenonly/ToggleActivity.java" \
    "$WORK/src/com/turtleslowi/spenonly/SPenTileService.java"

# 3. Convert .class to classes.dex
"$DX" --dex --output="$WORK/classes.dex" "$WORK/obj"

# 4. Build unsigned APK
"$AAPT" package -f -M "$WORK/AndroidManifest.xml" -S "$WORK/res" -I "$ANDROID_JAR" -F "$WORK/unsigned.apk"
(cd "$WORK" && "$AAPT" add unsigned.apk classes.dex)

# 5. Sign APK with ROM platform key
java -Djava.library.path=/mnt/out/crdroid/host/linux-x86/lib64 -jar "$SIGNAPK" "$CERT" "$KEY" "$WORK/unsigned.apk" /media/sf_EWE/SPenOnly.apk

ls -la /media/sf_EWE/SPenOnly.apk
echo "BUILD_SPENONLY_SUCCESS"
