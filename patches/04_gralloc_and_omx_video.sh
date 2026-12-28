#!/bin/bash
set -e

python3 - << 'PYEOF'
# 1. Fix gralloc mapper.cpp: NEVER write vaddr[1]/vaddr[2] in gralloc_lock (Oreo HIDL Gralloc0Mapper passes &void*, smashing stack canary!)
m_path = "/mnt/source/crdroid/hardware/samsung_slsi-cm/exynos5420/gralloc/mapper.cpp"
with open(m_path, "r") as f:
    s = f.read()

old_v = """    *vaddr = (void*)hnd->base;

    if (hnd->fd1 >= 0)
        vaddr[1] = (void*)hnd->base1;
    if (hnd->fd2 >= 0)
        vaddr[2] = (void*)hnd->base2;"""

new_v = """    *vaddr = (void*)hnd->base;
    /* NOTE: Oreo HIDL Gralloc0Mapper::lockBuffer passes &void* (single ptr),
     * so writing vaddr[1]/vaddr[2] smashes stack canary and kills omx@1.0-service. */"""

if old_v in s:
    s = s.replace(old_v, new_v, 1)
    with open(m_path, "w") as f:
        f.write(s)
    print("Patched gralloc/mapper.cpp")
else:
    print("gralloc/mapper.cpp already patched or pattern missing")

# 2. Fix Exynos_OSAL_Android.cpp: safe lock/importBuffer/unlock + populate vplanes[0..2] from private_handle_t
o_path = "/mnt/source/crdroid/hardware/samsung_slsi-cm/openmax/osal/Exynos_OSAL_Android.cpp"
with open(o_path, "r") as f:
    s = f.read()

if "#include <unordered_map>" not in s:
    s = "#include <mutex>\n#include <unordered_map>\n" + s

old_fn = """static int lockCnt = 0;"""
new_fn = """static int lockCnt = 0;
static std::mutex sImportMutex;
static std::unordered_map<const native_handle_t*, buffer_handle_t> sImportedHandles;"""
if "sImportedHandles" not in s:
    assert old_fn in s, "lockCnt not found"
    s = s.replace(old_fn, new_fn, 1)

old_lock_block = """    if (mapper.importBuffer(bufferHandle, &bufferHandle) != 0) {
        Exynos_OSAL_Log(EXYNOS_LOG_ERROR, "%s: mapper.importBuffer() failed", __func__);
        ret = OMX_ErrorUndefined;
        goto EXIT;
    }

    if (mapper.lock(bufferHandle, usage, bounds, vaddr) != 0) {
        Exynos_OSAL_Log(EXYNOS_LOG_ERROR, "%s: mapper.lock() fail", __func__);
        ret = OMX_ErrorUndefined;
        goto EXIT;
    }
    lockCnt++;
    Exynos_OSAL_Log(EXYNOS_LOG_TRACE, "%s: lockCnt:%d", __func__, lockCnt);

#ifdef USE_DMA_BUF
    vplanes[0].fd = priv_hnd->fd;
    vplanes[0].offset = 0;
    vplanes[1].fd = priv_hnd->fd1;
    vplanes[1].offset = 0;
    vplanes[2].fd = priv_hnd->fd2;
    vplanes[2].offset = 0;
#endif
    vplanes[0].addr = vaddr[0];
    vplanes[1].addr = vaddr[1];
    vplanes[2].addr = vaddr[2];

    *pStride = (OMX_U32)priv_hnd->stride;"""

new_lock_block = """    vaddr[0] = NULL;
    vaddr[1] = NULL;
    vaddr[2] = NULL;
    {
        buffer_handle_t origHandle = bufferHandle;
        buffer_handle_t lockedHandle = origHandle;
        void *vaddr0 = NULL;
        if (mapper.lock(lockedHandle, usage, bounds, &vaddr0) != 0) {
            if (mapper.importBuffer(origHandle, &lockedHandle) != 0) {
                Exynos_OSAL_Log(EXYNOS_LOG_ERROR, "%s: mapper.importBuffer() failed", __func__);
                ret = OMX_ErrorUndefined;
                goto EXIT;
            }
            if (mapper.lock(lockedHandle, usage, bounds, &vaddr0) != 0) {
                mapper.freeBuffer(lockedHandle);
                Exynos_OSAL_Log(EXYNOS_LOG_ERROR, "%s: mapper.lock() fail", __func__);
                ret = OMX_ErrorUndefined;
                goto EXIT;
            }
            std::lock_guard<std::mutex> _l(sImportMutex);
            sImportedHandles[origHandle] = lockedHandle;
        }
        bufferHandle = lockedHandle;
        vaddr[0] = vaddr0;
    }
    lockCnt++;
    Exynos_OSAL_Log(EXYNOS_LOG_TRACE, "%s: lockCnt:%d", __func__, lockCnt);

#ifdef USE_DMA_BUF
    priv_hnd = (private_handle_t *) bufferHandle;
    vplanes[0].fd = priv_hnd->fd;
    vplanes[0].offset = 0;
    vplanes[1].fd = priv_hnd->fd1;
    vplanes[1].offset = 0;
    vplanes[2].fd = priv_hnd->fd2;
    vplanes[2].offset = 0;
    vplanes[0].addr = vaddr[0] ? vaddr[0] : (void*)priv_hnd->base;
    vplanes[1].addr = (priv_hnd->fd1 >= 0) ? (void*)priv_hnd->base1 : NULL;
    vplanes[2].addr = (priv_hnd->fd2 >= 0) ? (void*)priv_hnd->base2 : NULL;
    *pStride = (OMX_U32)priv_hnd->stride;
#else
    vplanes[0].addr = vaddr[0];
    vplanes[1].addr = vaddr[1];
    vplanes[2].addr = vaddr[2];
    *pStride = (OMX_U32)priv_hnd->stride;
#endif"""

if old_lock_block in s:
    s = s.replace(old_lock_block, new_lock_block, 1)
    print("Patched Exynos_OSAL_LockANBHandle")
else:
    print("Exynos_OSAL_LockANBHandle already patched or pattern missing")

old_unlock_block = """    if (mapper.unlock(bufferHandle) != 0) {
        Exynos_OSAL_Log(EXYNOS_LOG_ERROR, "%s: mapper.unlock() fail", __func__);
        ret = OMX_ErrorUndefined;
        goto EXIT;
    }

    if (mapper.freeBuffer(bufferHandle) != 0) {
        Exynos_OSAL_Log(EXYNOS_LOG_ERROR, "%s: mapper.freeBuffer() fail", __func__);
        ret = OMX_ErrorUndefined;
        goto EXIT;
    }"""

new_unlock_block = """    {
        buffer_handle_t origHandle = bufferHandle;
        buffer_handle_t lockedHandle = origHandle;
        bool didImport = false;
        {
            std::lock_guard<std::mutex> _l(sImportMutex);
            auto it = sImportedHandles.find(origHandle);
            if (it != sImportedHandles.end()) {
                lockedHandle = it->second;
                sImportedHandles.erase(it);
                didImport = true;
            }
        }
        if (mapper.unlock(lockedHandle) != 0) {
            Exynos_OSAL_Log(EXYNOS_LOG_ERROR, "%s: mapper.unlock() fail", __func__);
            ret = OMX_ErrorUndefined;
            goto EXIT;
        }
        if (didImport) {
            if (mapper.freeBuffer(lockedHandle) != 0) {
                Exynos_OSAL_Log(EXYNOS_LOG_ERROR, "%s: mapper.freeBuffer() fail", __func__);
                ret = OMX_ErrorUndefined;
                goto EXIT;
            }
        }
    }"""

if old_unlock_block in s:
    s = s.replace(old_unlock_block, new_unlock_block, 1)
    print("Patched Exynos_OSAL_UnlockANBHandle")
else:
    print("Exynos_OSAL_UnlockANBHandle already patched or pattern missing")

with open(o_path, "w") as f:
    f.write(s)

# 3. Also set default H264 decoder level to 4.2 (1080p60)
h_path = "/mnt/source/crdroid/hardware/samsung_slsi-cm/openmax/component/video/dec/h264/Exynos_OMX_H264dec.c"
with open(h_path, "r") as f:
    hs = f.read()
if "pH264Dec->AVCComponent[i].eLevel     = OMX_VIDEO_AVCLevel4;" in hs:
    hs = hs.replace("pH264Dec->AVCComponent[i].eLevel     = OMX_VIDEO_AVCLevel4;",
                    "pH264Dec->AVCComponent[i].eLevel     = OMX_VIDEO_AVCLevel42;", 1)
    with open(h_path, "w") as f:
        f.write(hs)
    print("Patched Exynos_OMX_H264dec.c to AVCLevel42")
PYEOF

cd /mnt/source/crdroid
export LC_ALL=C OUT_DIR=/mnt/out/crdroid
source build/envsetup.sh
lunch lineage_v1awifi-userdebug
mmm -j8 hardware/samsung_slsi-cm/exynos5420/gralloc hardware/samsung_slsi-cm/openmax
mkdir -p /media/sf_EWE/omx_fix
cp -v /mnt/out/crdroid/target/product/v1awifi/system/vendor/lib/hw/gralloc.exynos5.so /media/sf_EWE/gralloc.exynos5_opt.so
cp -v /mnt/out/crdroid/target/product/v1awifi/system/lib/omx/libOMX.Exynos.*.so /media/sf_EWE/omx_fix/
cp -v /mnt/out/crdroid/target/product/v1awifi/system/lib/libOMX.Exynos.*.so /media/sf_EWE/omx_fix/ 2>/dev/null || true
ls -la /media/sf_EWE/gralloc.exynos5_opt.so /media/sf_EWE/omx_fix/
