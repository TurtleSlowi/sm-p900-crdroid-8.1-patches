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
