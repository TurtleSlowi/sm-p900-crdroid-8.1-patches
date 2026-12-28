#!/system/bin/sh
# Dynamic Screen-Off Deep Sleep + Aggressive Deep Doze Manager for SM-P900 (Exynos 5420)
# Zero polling, zero wakeups: blocks on logd events socket for power_screen_state transitions.

DOZE_PID=""

set_screen_on() {
    # Cancel pending doze timer if user woke screen within 20s
    if [ -n "$DOZE_PID" ]; then
        kill "$DOZE_PID" 2>/dev/null
        DOZE_PID=""
    fi
    # Restore 100% full screen-on performance immediately
    echo 800000 > /sys/devices/system/cpu/cpufreq/iks-cpufreq/min_freq 2>/dev/null
    echo 800000 > /sys/devices/system/cpu/cpu0/cpufreq/scaling_min_freq 2>/dev/null
    echo 800000 > /sys/devices/system/cpu/cpu1/cpufreq/scaling_min_freq 2>/dev/null
    echo 800000 > /sys/devices/system/cpu/cpu2/cpufreq/scaling_min_freq 2>/dev/null
    echo 800000 > /sys/devices/system/cpu/cpu3/cpufreq/scaling_min_freq 2>/dev/null
    echo 533000 > /sys/class/devfreq/exynos5-busfreq-mif/min_freq 2>/dev/null
    echo 333000 > /sys/class/devfreq/exynos5-busfreq-int/min_freq 2>/dev/null
    echo 350 > /sys/devices/platform/mali.0/dvfs_min_lock 2>/dev/null
    # Exit forced Doze cleanly
    /system/bin/dumpsys deviceidle unforce >/dev/null 2>&1 &
    # Anti-lockout failsafe: always re-enable finger touch & capacitive keys on screen wake
    echo 1 > /sys/class/sec/tsp/input/enabled 2>/dev/null
    echo 1 > /sys/class/sec/sec_touchkey/touchkey_enabled 2>/dev/null
}

set_screen_off() {
    # Drop CPU/Bus/GPU locks immediately so Exynos 5420 enters A7 250MHz & Deep Sleep
    echo 250000 > /sys/devices/system/cpu/cpufreq/iks-cpufreq/min_freq 2>/dev/null
    echo 250000 > /sys/devices/system/cpu/cpu0/cpufreq/scaling_min_freq 2>/dev/null
    echo 250000 > /sys/devices/system/cpu/cpu1/cpufreq/scaling_min_freq 2>/dev/null
    echo 250000 > /sys/devices/system/cpu/cpu2/cpufreq/scaling_min_freq 2>/dev/null
    echo 250000 > /sys/devices/system/cpu/cpu3/cpufreq/scaling_min_freq 2>/dev/null
    echo 0 > /sys/class/devfreq/exynos5-busfreq-mif/min_freq 2>/dev/null
    echo 0 > /sys/class/devfreq/exynos5-busfreq-int/min_freq 2>/dev/null
    echo 0 > /sys/devices/platform/mali.0/dvfs_min_lock 2>/dev/null

    # After 20s grace period, enter Android Deep Doze (instead of waiting 65 minutes)
    if [ -n "$DOZE_PID" ]; then
        kill "$DOZE_PID" 2>/dev/null
    fi
    (
        sleep 20
        /system/bin/dumpsys deviceidle force-idle deep >/dev/null 2>&1
    ) &
    DOZE_PID=$!
}

/system/bin/logcat -b events -T 1 -v raw power_screen_state:I *:S | while IFS= read -r line; do
    case "$line" in
        "[0,"*)
            set_screen_off
            ;;
        "[1,"*)
            set_screen_on
            ;;
    esac
done
