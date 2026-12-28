#!/bin/bash
set -e
export LC_ALL=C
export OUT_DIR=/mnt/out/crdroid
export PATH=/usr/local/bin:$PATH

cd /mnt/source/crdroid

python3 - << 'EOF'
hw_path = "/mnt/source/crdroid/device/samsung/exynos5420-common/camera/ExynosCameraHWInterface.cpp"
with open(hw_path, "r") as f:
    hw = f.read()

start = hw.index("typedef int (*exynos_get_fd_fn)")
end = hw.index("void HAL_camera_device_set_callbacks(")

new_block = """#include <map>
#include <mutex>
static camera_request_memory s_real_get_memory[MAX_NUM_OF_CAMERA] = {NULL, NULL};
static void *s_real_user[MAX_NUM_OF_CAMERA] = {NULL, NULL};
static int s_cam_ion_fd = -1;
struct WrappedCamMem {
    camera_release_memory real_release;
    int ion_fd;
};
static std::mutex s_mem_map_lock;
static std::map<camera_memory_t*, WrappedCamMem> s_mem_map;

static void wrap_release_memory(camera_memory_t *mem) {
    WrappedCamMem info = {NULL, -1};
    {
        std::lock_guard<std::mutex> _l(s_mem_map_lock);
        auto it = s_mem_map.find(mem);
        if (it != s_mem_map.end()) {
            info = it->second;
            s_mem_map.erase(it);
        }
    }
    if (info.real_release) info.real_release(mem);
    if (info.ion_fd >= 0) close(info.ion_fd);
}

static camera_memory_t* wrap_get_memory_impl(int camId, int fd, size_t buf_size, unsigned int num_bufs, void *arg) {
    if (!s_real_get_memory[camId]) return NULL;
    void *user = s_real_user[camId];
    int use_fd = fd;
    int owned_ion_fd = -1;
    if (use_fd < 0 && buf_size > 0 && num_bufs > 0) {
        if (s_cam_ion_fd < 0) s_cam_ion_fd = ion_open();
        if (s_cam_ion_fd >= 0) {
            size_t pagesize = 4096;
            size_t total = ((buf_size * num_bufs + pagesize - 1) & ~(pagesize - 1));
            int alloc_fd = -1;
            if (ion_alloc_fd(s_cam_ion_fd, total, 0, ION_HEAP_SYSTEM_MASK, 0, &alloc_fd) == 0 && alloc_fd >= 0) {
                use_fd = alloc_fd;
                owned_ion_fd = alloc_fd;
            }
        }
    }
    camera_memory_t *mem = s_real_get_memory[camId](use_fd, buf_size, num_bufs, user);
    if (mem && arg && arg != user && owned_ion_fd >= 0) {
        *(int *)arg = owned_ion_fd;
        {
            std::lock_guard<std::mutex> _l(s_mem_map_lock);
            s_mem_map[mem] = {mem->release, owned_ion_fd};
        }
        mem->release = wrap_release_memory;
    } else {
        if (owned_ion_fd >= 0) close(owned_ion_fd);
        if (mem && arg && arg != user) *(int *)arg = 1;
    }
    return mem;
}
static camera_memory_t* wrap_get_memory_0(int fd, size_t buf_size, unsigned int num_bufs, void *arg) {
    return wrap_get_memory_impl(0, fd, buf_size, num_bufs, arg);
}
static camera_memory_t* wrap_get_memory_1(int fd, size_t buf_size, unsigned int num_bufs, void *arg) {
    return wrap_get_memory_impl(1, fd, buf_size, num_bufs, arg);
}

"""

hw = hw[:start] + new_block + hw[end:]
with open(hw_path, "w") as f:
    f.write(hw)
print("Patched ExynosCameraHWInterface.cpp cleanly")
EOF

source build/envsetup.sh
lunch lineage_v1awifi-userdebug
mmm device/samsung/exynos5420-common/camera -j8
cp -f /mnt/out/crdroid/target/product/v1awifi/system/lib/hw/camera.universal5420.so /media/sf_EWE/camera.universal5420_fix.so
ls -la /media/sf_EWE/camera.universal5420_fix.so
