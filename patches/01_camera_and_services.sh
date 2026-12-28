#!/bin/bash
set -e
export LC_ALL=C
export OUT_DIR=/mnt/out/crdroid
export PATH=/usr/local/bin:$PATH

cd /mnt/source/crdroid

python3 - << 'EOF'
# 1. Patch CameraDevice.cpp
cd_path = "/mnt/source/crdroid/hardware/interfaces/camera/device/1.0/default/CameraDevice.cpp"
with open(cd_path, "r") as f:
    cd = f.read()

old_sget = """camera_memory_t* CameraDevice::sGetMemory(int fd, size_t buf_size, uint_t num_bufs, void *user) {
    ALOGV("%s", __FUNCTION__);
    CameraDevice* object = static_cast<CameraDevice*>(user);
    if (object->mDeviceCallback == nullptr) {
        ALOGE("%s: camera HAL request memory while camera is not opened!", __FUNCTION__);
        return nullptr;
    }

    CameraHeapMemory* mem;
    if (fd < 0) {
        mem = new CameraHeapMemory(object->mAshmemAllocator, buf_size, num_bufs);
    } else {
        mem = new CameraHeapMemory(fd, buf_size, num_bufs);
    }
    mem->incStrong(mem);
    hidl_handle hidlHandle = mem->mHidlHandle;"""

new_sget = """extern "C" int exynos_get_cam_mem_fd(const camera_memory_t *data) {
    if (!data || !data->handle) return -1;
    const camera_memory_t *base = data;
    typedef android::hardware::camera::device::V1_0::implementation::CameraDevice::CameraHeapMemory CHM;
    CHM *mem = static_cast<CHM*>(base->handle);
    if (!mem || !mem->mHidlHandle || mem->mHidlHandle->numFds < 1) return -1;
    return mem->mHidlHandle->data[0];
}

camera_memory_t* CameraDevice::sGetMemory(int fd, size_t buf_size, uint_t num_bufs, void *user) {
    ALOGV("%s", __FUNCTION__);
    if (!user) {
        ALOGE("%s: user is null!", __FUNCTION__);
        return nullptr;
    }
    CameraDevice* object = static_cast<CameraDevice*>(user);
    if (object->mDeviceCallback == nullptr) {
        ALOGE("%s: camera HAL request memory while camera is not opened!", __FUNCTION__);
        return nullptr;
    }

    CameraHeapMemory* mem;
    if (fd < 0) {
        mem = new CameraHeapMemory(object->mAshmemAllocator, buf_size, num_bufs);
    } else {
        mem = new CameraHeapMemory(fd, buf_size, num_bufs);
    }
    if (!mem->mHidlHandle) {
        ALOGE("%s: CameraHeapMemory alloc/map failed!", __FUNCTION__);
        delete mem;
        return nullptr;
    }
    mem->incStrong(mem);
    hidl_handle hidlHandle = mem->mHidlHandle;"""

if "exynos_get_cam_mem_fd" not in cd:
    assert old_sget in cd, "old_sget not found in CameraDevice.cpp"
    cd = cd.replace(old_sget, new_sget, 1)
    with open(cd_path, "w") as f:
        f.write(cd)
print("CameraDevice.cpp OK")

# 2. Patch device/samsung/exynos5420-common/camera/ExynosCameraHWInterface.cpp
hw_path = "/mnt/source/crdroid/device/samsung/exynos5420-common/camera/ExynosCameraHWInterface.cpp"
with open(hw_path, "r") as f:
    hw = f.read()

old_inc = '#include "ExynosCameraAutoTimer.h"'
new_inc = '#include "ExynosCameraAutoTimer.h"\n#include <dlfcn.h>'
if "<dlfcn.h>" not in hw:
    assert old_inc in hw, "old_inc not found"
    hw = hw.replace(old_inc, new_inc, 1)

old_cb = """void HAL_camera_device_set_callbacks(struct camera_device *dev,
        camera_notify_callback notify_cb,
        camera_data_callback data_cb,
        camera_data_timestamp_callback data_cb_timestamp,
        camera_request_memory get_memory,
        void* user)
{
    ExynosCameraAutoTimer autoTimer(__func__);

    ALOGV("DEBUG(%s):", __func__);
    obj(dev)->setCallbacks(notify_cb, data_cb, data_cb_timestamp,
                           get_memory,
                           user);
}"""

new_cb = """typedef int (*exynos_get_fd_fn)(const camera_memory_t *);
static camera_request_memory s_real_get_memory[MAX_NUM_OF_CAMERA] = {NULL, NULL};
static void *s_real_user[MAX_NUM_OF_CAMERA] = {NULL, NULL};

static camera_memory_t* wrap_get_memory_impl(int camId, int fd, size_t buf_size, unsigned int num_bufs, void *arg) {
    if (!s_real_get_memory[camId]) return NULL;
    void *user = s_real_user[camId];
    camera_memory_t *mem = s_real_get_memory[camId](fd, buf_size, num_bufs, user);
    if (mem && arg && arg != user) {
        static exynos_get_fd_fn get_fd_fn = NULL;
        static bool looked_up = false;
        if (!looked_up) {
            looked_up = true;
            void *h = dlopen("camera.device@1.0-impl.so", RTLD_NOLOAD);
            if (!h) h = dlopen("/system/vendor/lib/camera.device@1.0-impl.so", RTLD_NOLOAD);
            if (h) get_fd_fn = (exynos_get_fd_fn)dlsym(h, "exynos_get_cam_mem_fd");
        }
        int ashmem_fd = get_fd_fn ? get_fd_fn(mem) : -1;
        *(int *)arg = (ashmem_fd > 0) ? ashmem_fd : 1;
    }
    return mem;
}
static camera_memory_t* wrap_get_memory_0(int fd, size_t buf_size, unsigned int num_bufs, void *arg) {
    return wrap_get_memory_impl(0, fd, buf_size, num_bufs, arg);
}
static camera_memory_t* wrap_get_memory_1(int fd, size_t buf_size, unsigned int num_bufs, void *arg) {
    return wrap_get_memory_impl(1, fd, buf_size, num_bufs, arg);
}

void HAL_camera_device_set_callbacks(struct camera_device *dev,
        camera_notify_callback notify_cb,
        camera_data_callback data_cb,
        camera_data_timestamp_callback data_cb_timestamp,
        camera_request_memory get_memory,
        void* user)
{
    ExynosCameraAutoTimer autoTimer(__func__);

    ALOGV("DEBUG(%s):", __func__);
    int cameraId = obj(dev)->getCameraId();
    camera_request_memory cb_mem = get_memory;
    if (cameraId >= 0 && cameraId < MAX_NUM_OF_CAMERA && get_memory) {
        s_real_get_memory[cameraId] = get_memory;
        s_real_user[cameraId] = user;
        cb_mem = (cameraId == 0) ? wrap_get_memory_0 : wrap_get_memory_1;
    }
    obj(dev)->setCallbacks(notify_cb, data_cb, data_cb_timestamp,
                           cb_mem,
                           user);
}"""

if "wrap_get_memory_impl" not in hw:
    assert old_cb in hw, "old_cb not found"
    hw = hw.replace(old_cb, new_cb, 1)
    with open(hw_path, "w") as f:
        f.write(hw)
print("ExynosCameraHWInterface.cpp OK")

# 3. Patch CameraService.cpp to pre-cache shim metadata at boot
cs_path = "/mnt/source/crdroid/frameworks/av/services/camera/libcameraservice/CameraService.cpp"
with open(cs_path, "r") as f:
    cs = f.read()

old_cs = """    res = enumerateProviders();
    if (res == OK) {
        mInitialized = true;
    }"""
new_cs = """    res = enumerateProviders();
    if (res == OK) {
        mInitialized = true;
        for (int i = 0; i < mNumberOfNormalCameras; i++) {
            CameraParameters p;
            getLegacyParametersLazy(i, &p);
        }
    }"""

if "getLegacyParametersLazy(i, &p);" not in cs:
    assert old_cs in cs, "old_cs not found"
    cs = cs.replace(old_cs, new_cs, 1)
    with open(cs_path, "w") as f:
        f.write(cs)
print("CameraService.cpp OK")
EOF

source build/envsetup.sh
lunch lineage_v1awifi-userdebug
mmm hardware/interfaces/camera/device/1.0/default device/samsung/exynos5420-common/camera frameworks/av/services/camera/libcameraservice frameworks/base/services -j8

cp -f /mnt/out/crdroid/target/product/v1awifi/system/vendor/lib/camera.device@1.0-impl.so /media/sf_EWE/camera.device@1.0-impl_fix.so
cp -f /mnt/out/crdroid/target/product/v1awifi/system/lib/hw/camera.universal5420.so /media/sf_EWE/camera.universal5420_fix.so
cp -f /mnt/out/crdroid/target/product/v1awifi/system/lib/libcameraservice.so /media/sf_EWE/libcameraservice_fix.so
cp -f /mnt/out/crdroid/target/product/v1awifi/system/framework/services.jar /media/sf_EWE/services_fix.jar
ls -la /media/sf_EWE/*_fix.*
