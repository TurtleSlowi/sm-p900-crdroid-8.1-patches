#!/system/bin/sh
export LD_PRELOAD=/system/lib/libdmitry.so
exec /system/bin/gpsd.bin "$@"
