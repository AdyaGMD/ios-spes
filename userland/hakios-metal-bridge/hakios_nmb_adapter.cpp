// SPDX-License-Identifier: MIT
// hakios-metal adapter implementing the 124 nmb_* symbols of NativeMetalObjects.h
// underneath spes's untouched iOS 16.7 NativeBridgeMetalFrontend.mm.
//
// Preserves all frontend wins (SPES_BG_CACHE=1, SPES_BVCM_MODE=1, SPES_BAR_CACHE=1,
// SPES_BAR_FUSE=1, real Home Indicator bar, full 1125x2436, Wi-Fi auto-join).
// Opt-in alternate backend (NegroniMetal-hakios) — metal2vulkan remains instant fallback.

#include "NativeMetalObjects.h"

#include "hakios-metal/a6xx.hpp"
#include "hakios-metal/command.hpp"
#include "hakios-metal/compiler.hpp"
#include "hakios-metal/gpu.hpp"
#include "hakios-metal/hakios_metal.h"
#include "hakios-metal/metallib.hpp"
#include "hakios-metal/render.hpp"
#include "hakios-metal/texture.hpp"
#include "../tests/fixtures/null_fs_bc.hpp"

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <condition_variable>
#include <cstdarg>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <deque>
#include <dlfcn.h>
#include <fcntl.h>
#include <unistd.h>
#include <map>
#include <memory>
#include <mutex>
#include <set>
#include <string>
#include <thread>
#include <vector>

using namespace hakios::metal;

namespace hakios::metal {
std::shared_ptr<Buffer> newAppBuffer(Gpu& gpu, uint64_t length, std::string* why);
}

namespace {

thread_local std::string gLastError;
thread_local std::string gLastWarning;

void setErr(const std::string& s) {
    gLastError = s;
}

extern "C" void sm2_logs(const char *s);

// Log first N diagnostics directly to NMTL log (/dev/console + metal.log)
void hmLog(const char* fmt, ...) __attribute__((format(printf, 1, 2)));
void hmLog(const char* fmt, ...) {
    char buf[512];
    va_list ap;
    va_start(ap, fmt);
    int n = vsnprintf(buf, sizeof(buf), fmt, ap);
    va_end(ap);
    sm2_logs(buf);
    if (n > 0) {
        static std::atomic<int> tfd{-2};
        int fd = tfd.load(std::memory_order_relaxed);
        if (fd == -2) {
            int f = open("/private/var/db/negronimetal/hmtrace.log", O_WRONLY | O_APPEND | O_CREAT, 0666);
            int expected = -2;
            if (tfd.compare_exchange_strong(expected, f)) fd = f;
            else { if (f >= 0) close(f); fd = expected; }
        }
        if (fd >= 0) {
            static std::atomic<int> tcnt{0};
            if (tcnt.fetch_add(1, std::memory_order_relaxed) < 250) {
                char line[520];
                int m = std::min(n, int(sizeof(buf)) - 1);
                memcpy(line, buf, m);
                line[m] = '\n';
                write(fd, line, size_t(m + 1));
                fsync(fd);
            }
        }
    }
}

template <typename T>
T* fail(const std::string& s) {
    setErr(s);
    static std::atomic<int> fn{0};
    if (fn++ < 30) hmLog("hm-bridge: FAIL: %s", s.c_str());
    return nullptr;
}

size_t copyStr(const std::string& s, char* out, size_t size) {
    if (out != nullptr && size != 0) {
        size_t n = std::min(s.size(), size - 1);
        memcpy(out, s.data(), n);
        out[n] = '\0';
    }
    return s.size();
}

std::atomic<int> gAfter13{-1};
void trace13(const char* tag, uint64_t a = 0, uint64_t b = 0) {
    int n = gAfter13.load();
    if (n >= 0 && n < 25) {
        gAfter13++;
        hmLog("hm-trace13[%d]: %s a=%llu b=%llu", n, tag, (unsigned long long)a, (unsigned long long)b);
    }
}

bool envBool(const char* name, bool dflt) {
    const char* v = getenv(name);
    if (!v || !*v) return dflt;
    return v[0] != '0' && v[0] != 'n' && v[0] != 'N' && v[0] != 'f' && v[0] != 'F';
}

bool gmemEnabled() {
    // On spes Adreno 610 (132 KiB GMEM), sysmem beat GMEM 3x on 1125x2436 (4.26 ms vs 12.77 ms).
    // Default sysmem; A/B test with SPES_HM_GMEM=1.
    static const bool on = envBool("SPES_HM_GMEM", false);
    return on;
}

// --- Static A610 device answer table ------------------------------------------------------------

struct AnswerSpec {
    const char* selector;
    uint32_t kind;
    uint64_t value;
};

static const AnswerSpec kAnswers[] = {
    // Synced to working m2v A610 answers (NativeMetalObjects.rs + private_properties.rs).
    // Selectors already implemented on NBDeviceMethods (hasUnifiedMemory, isLowPower, isHeadless, isRemovable,
    // maxBufferLength, recommendedMaxWorkingSetSize, registryID, maxThreadsPerThreadgroup,
    // iosurfaceReadOnlyTextureAlignmentBytes, supportsFeatureSet:) are omitted here.
    {"gpuCoreCount", NMB_ANSWER_COUNT, 1},
    {"maxVertexAmplificationCount", NMB_ANSWER_COUNT, 1},
    {"deviceLinearTextureAlignmentBytes", NMB_ANSWER_COUNT, 256},
    {"linearTextureAlignmentBytes", NMB_ANSWER_COUNT, 256},
    {"iosurfaceTextureAlignmentBytes", NMB_ANSWER_COUNT, 256},
    {"maxVertexBuffers", NMB_ANSWER_COUNT, 31},
    {"maxFragmentBuffers", NMB_ANSWER_COUNT, 31},
    {"maxComputeBuffers", NMB_ANSWER_COUNT, 31},
    {"maxTileBuffers", NMB_ANSWER_COUNT, 31},
    {"maxVertexTextures", NMB_ANSWER_COUNT, 128},
    {"maxFragmentTextures", NMB_ANSWER_COUNT, 128},
    {"maxComputeTextures", NMB_ANSWER_COUNT, 128},
    {"maxTileTextures", NMB_ANSWER_COUNT, 128},
    {"maxVertexSamplers", NMB_ANSWER_COUNT, 16},
    {"maxFragmentSamplers", NMB_ANSWER_COUNT, 16},
    {"maxComputeSamplers", NMB_ANSWER_COUNT, 16},
    {"maxTileSamplers", NMB_ANSWER_COUNT, 16},
    {"maxComputeLocalMemorySizes", NMB_ANSWER_COUNT, 31},
    {"maxComputeThreadgroupMemory", NMB_ANSWER_COUNT, 16384},
    {"maxComputeThreadgroupMemoryAlignmentBytes", NMB_ANSWER_COUNT, 16},
    {"maxPredicatedNestingDepth", NMB_ANSWER_COUNT, 0},
    {"maxRasterizationRateLayerCount", NMB_ANSWER_COUNT, 2},
    {"maxTextureWidth2D", NMB_ANSWER_COUNT, 16384},
    {"maxTextureHeight2D", NMB_ANSWER_COUNT, 16384},
    {"maxTextureLayers", NMB_ANSWER_COUNT, 2048},
    {"maxTotalComputeThreadsPerThreadgroup", NMB_ANSWER_COUNT, 1024},
    {"maxViewportCount", NMB_ANSWER_COUNT, 1},
    {"maxThreadgroupMemoryLength", NMB_ANSWER_COUNT, 16384},
    {"argumentBuffersSupport", NMB_ANSWER_COUNT, 0},
    {"readWriteTextureSupport", NMB_ANSWER_COUNT, 2},
    {"maxColorAttachments", NMB_ANSWER_COUNT, 8},
    {"minConstantBufferAlignmentBytes", NMB_ANSWER_COUNT, 4},
    {"deviceLinearReadOnlyTextureAlignmentBytes", NMB_ANSWER_COUNT, 256},
    {"isFramebufferReadSupported", NMB_ANSWER_FLAG, 1},
    {"isLargeMRTSupported", NMB_ANSWER_FLAG, 0},
    {"isRGB10A2GammaSupported", NMB_ANSWER_FLAG, 0},
    {"supportsBufferWithAddressRanges", NMB_ANSWER_FLAG, 0},
    {"supportsBufferWithIOSurface", NMB_ANSWER_FLAG, 0},
    {"supportsCommandBufferJump", NMB_ANSWER_FLAG, 0},
    {"supportsComputeCompressedTextureWrite", NMB_ANSWER_FLAG, 0},
    {"supportsConditionalLoadStore", NMB_ANSWER_FLAG, 0},
    {"supportsDynamicAttributeStride", NMB_ANSWER_FLAG, 0},
    {"supportsExtendedXR10Formats", NMB_ANSWER_FLAG, 0},
    {"supportsFloat16BCubicFiltering", NMB_ANSWER_FLAG, 0},
    {"supportsHeapWithAddressRanges", NMB_ANSWER_FLAG, 0},
    {"supportsImageBlocks", NMB_ANSWER_FLAG, 0},
    {"supportsMemoryOrderAtomics", NMB_ANSWER_FLAG, 0},
    {"supportsNativeHardwareFP16", NMB_ANSWER_FLAG, 1},
    {"supportsNonSquareTileShaders", NMB_ANSWER_FLAG, 0},
    {"supportsProgrammableSamplePositions", NMB_ANSWER_FLAG, 0},
    {"supportsResourceDetachBacking", NMB_ANSWER_FLAG, 0},
    {"supportsSharedTextureHandles", NMB_ANSWER_FLAG, 1},
    {"supportsSIMDReduction", NMB_ANSWER_FLAG, 0},
    {"supportsSIMDShuffleAndFill", NMB_ANSWER_FLAG, 0},
    {"supportsTexture2DMultisampleArray", NMB_ANSWER_FLAG, 0},
    {"supportsTileShaders", NMB_ANSWER_FLAG, 0},
    {"areRasterOrderGroupsSupported", NMB_ANSWER_FLAG, 0},
    {"supportsRasterOrderGroups", NMB_ANSWER_FLAG, 0},
    {"isDepth24Stencil8PixelFormatSupported", NMB_ANSWER_FLAG, 0},
    {"areProgrammableSamplePositionsSupported", NMB_ANSWER_FLAG, 0},
    {"supports32BitFloatFiltering", NMB_ANSWER_FLAG, 1},
    {"supportsMemorylessRenderTargets", NMB_ANSWER_FLAG, 1},
    {"supportsSamplerReductionMode", NMB_ANSWER_FLAG, 0},
    {"supportsYCBCRFormats12", NMB_ANSWER_FLAG, 0},
    {"supportsYCBCRPackedFormats12", NMB_ANSWER_FLAG, 0},
    {"supportsSIMDGroup", NMB_ANSWER_FLAG, 1},
    {"minimumLinearTextureAlignmentForPixelFormat:", NMB_ANSWER_COUNT_ARG, 256},
    {"supportsTextureSampleCount:", NMB_ANSWER_FLAG_ARG, 0},
    {"supportsVertexAmplificationCount:", NMB_ANSWER_FLAG_ARG, 0},
    {"supportsRasterizationRateMapWithLayerCount:", NMB_ANSWER_FLAG_ARG, 0},
    {"supportsFamily:", NMB_ANSWER_FLAG_ARG, 0},
    {"supportsPrimitiveType:", NMB_ANSWER_FLAG_ARG, 1},
    {"supportsTextureWriteRoundingMode:", NMB_ANSWER_FLAG_ARG, 0},
};

// --- Global shader stage/pipeline cache counters ------------------------------------------------

std::atomic<uint64_t> gPipeMakes{0}, gPipeTotalUs{0}, gPipeMaxUs{0}, gPipeFailed{0};
std::atomic<uint64_t> gWarnCount{0};

std::mutex gNullFsLock;
std::shared_ptr<CompiledStage> gNullFsStage;

std::shared_ptr<CompiledStage> getNullFsStage(std::string* why) {
    std::lock_guard<std::mutex> g(gNullFsLock);
    if (!gNullFsStage) {
        auto s = compileStage(kernels::null_fs_bc, kernels::null_fs_bc_size, why);
        if (s) gNullFsStage = std::shared_ptr<CompiledStage>(std::move(s));
    }
    return gNullFsStage;
}

// Convert Metal MTLDataType + raw bytes into hakios-metal FunctionConstant
bool fillFunctionConstant(const NmbConstant& c, FunctionConstant* out) {
    out->index = uint32_t(c.index);
    out->bits = 0;
    out->bitsHi = 0;
    if (!c.bytes || c.length == 0) return true;
    const size_t n = std::min<size_t>(size_t(c.length), 16);
    uint8_t buf[16] = {};
    memcpy(buf, c.bytes, n);
    memcpy(&out->bits, buf, 8);
    memcpy(&out->bitsHi, buf + 8, 8);
    return true;
}

TextureDesc toTextureDesc(const NmbTextureDescriptor& d) {
    TextureDesc td{};
    td.type = TextureType(d.type);
    td.format = PixelFormat(d.format);
    td.width = uint32_t(d.width);
    td.height = uint32_t(std::max<uint64_t>(d.height, 1));
    td.depth = uint32_t(std::max<uint64_t>(d.type == 7 ? d.depth : d.array_length, 1));
    td.mipLevels = uint32_t(std::max<uint64_t>(d.levels, 1));
    td.samples = uint32_t(std::max<uint64_t>(d.samples, 1));
    td.usage = uint32_t(d.usage ? d.usage : 1);
    // MTLStorageModeMemoryless == 3 in (options >> 4) & 0xf
    td.memoryless = ((d.options >> 4) & 0xfu) == 3u;
    return td;
}

bool isValidPixelFormat(uint64_t fmt, const FormatInfo** out) {
    const FormatInfo* fi = formatInfo(PixelFormat(fmt));
    if (out) *out = fi;
    return fi != nullptr;
}

uint32_t mapPrimitive(uint64_t p) {
    switch (p) {
    case 0: return uint32_t(Primitive::kPoint);
    case 1: return uint32_t(Primitive::kLine);
    case 2: return uint32_t(Primitive::kLineStrip);
    case 3: return uint32_t(Primitive::kTriangle);
    case 4: return uint32_t(Primitive::kTriangleStrip);
    default: return uint32_t(Primitive::kTriangle);
    }
}

uint64_t nowUs() {
    using namespace std::chrono;
    return uint64_t(duration_cast<microseconds>(steady_clock::now().time_since_epoch()).count());
}

}  // namespace

// --- Opaque handle definitions ------------------------------------------------------------------

struct NmbDevice {
    std::unique_ptr<Gpu> gpu;
    std::string name;
    std::string cacheDir;
    uint64_t chipId = a6xx::kChipId;
    uint64_t maxBuffer = 256ull << 20;
};

struct NmbBuffer {
    NmbDevice* dev = nullptr;
    std::shared_ptr<Buffer> buf;
    bool noCopy = false;
    uint64_t origOffset = 0;  // sub-page offset if pointer wasn't page-aligned
    uint64_t logicalLen = 0;
};

struct NmbHeap {
    NmbDevice* dev = nullptr;
    uint64_t type = 0;
    uint64_t size = 0;
    uint64_t used = 0;
    uint64_t options = 0;
    std::mutex lock;
};

struct NmbTexture {
    NmbDevice* dev = nullptr;
    std::shared_ptr<Texture> tex;
    NmbTextureDescriptor desc{};
    uint32_t surfaceSeed = 0;
    bool ubwcTagged = false;
};

struct NmbLibrary {
    NmbDevice* dev = nullptr;
    std::vector<uint8_t> data;
    bool isBareAir = false;
    MetalLibrary parsed;
    std::vector<std::string> names;
};

struct NmbFunction {
    NmbDevice* dev = nullptr;
    std::vector<uint8_t> bitcode;
    std::string name;
    uint64_t type = 0;  // MTLFunctionType: 1 vs, 2 fs, 3 kernel
    FunctionConstants constants;
};

struct NmbComputePipeline {
    NmbDevice* dev = nullptr;
    std::shared_ptr<CompiledKernel> kernel;
    std::vector<std::pair<uint32_t, std::shared_ptr<Sampler>>> inlineSamplers;
};

struct NmbRenderPipeline {
    NmbDevice* dev = nullptr;
    std::shared_ptr<CompiledProgram> prog;
    std::vector<std::pair<uint32_t, std::shared_ptr<Sampler>>> vsInlineSamplers;
    std::vector<std::pair<uint32_t, std::shared_ptr<Sampler>>> fsInlineSamplers;
    uint64_t colorFormat[8] = {};
    uint64_t depthFormat = 0;
    uint64_t stencilFormat = 0;
    uint64_t samples = 1;
    uint32_t colorMask = 0;
};

struct NmbSampler {
    NmbDevice* dev = nullptr;
    std::shared_ptr<Sampler> sampler;
};

struct NmbDepthStencil {
    DepthState depth{};
    StencilState stencil{};
};

struct NmbEvent {
    NmbDevice* dev = nullptr;
    bool shared = false;
    std::mutex lock;
    std::condition_variable cv;
    uint64_t value = 0;
    struct Waiter {
        uint64_t target;
        void (*handler)(void*, uint64_t);
        void* ctx;
    };
    std::vector<Waiter> waiters;
};

struct NmbFence {
    std::atomic<uint64_t> epoch{0};
};

struct NmbBinaryArchive {
    NmbDevice* dev = nullptr;
    std::string path;
};

struct NmbQueue {
    NmbDevice* dev = nullptr;
    std::shared_ptr<CommandQueue> q;
};

struct NmbCommandBuffer {
    std::atomic<uint32_t> refs{1};
    NmbQueue* queue = nullptr;
    std::shared_ptr<CommandBuffer> cb;
    std::vector<std::pair<NmbEvent*, uint64_t>> waitEvents;
    std::vector<std::pair<NmbEvent*, uint64_t>> signalEvents;
    std::vector<std::pair<void (*)(void*), void*>> completedHandlers;
    std::vector<std::pair<void (*)(void*), void*>> scheduledHandlers;
    std::mutex lock;
    bool committed = false;
    bool failed = false;
    std::string err;
    uint64_t gpuStartUs = 0;
    uint64_t gpuEndUs = 0;

    void retain() { refs.fetch_add(1, std::memory_order_relaxed); }
    void release() {
        if (refs.fetch_sub(1, std::memory_order_acq_rel) == 1) delete this;
    }
};

struct EncSlotBuf {
    std::shared_ptr<Buffer> buf;
    uint64_t origOffset = 0;
    uint64_t offset = 0;
};

struct NmbEncoder {
    enum Kind { kCompute, kBlit, kRender } kind = kCompute;
    NmbCommandBuffer* ncb = nullptr;
    bool ended = false;
    bool discarded = false;

    // Resource tables: 0 compute, 1 vertex, 2 fragment
    EncSlotBuf buffers[3][32];
    std::shared_ptr<Texture> textures[3][32];
    std::shared_ptr<Sampler> samplers[3][32];
    uint32_t maxBuf[3] = {0, 0, 0};
    uint32_t maxTex[3] = {0, 0, 0};
    uint32_t maxSamp[3] = {0, 0, 0};

    // Per-encoder staging slab for setBytes
    std::shared_ptr<Buffer> bytesSlab;
    uint64_t bytesPos = 0;

    // Compute state
    NmbComputePipeline* cpipe = nullptr;
    uint32_t tgBytes = 0;

    // Render state
    NmbRenderPipeline* rpipe = nullptr;
    NmbDepthStencil* ds = nullptr;
    RenderPass pass{};
    NmbPassAttachment rawColors[8] = {};
    NmbPassAttachment rawDepth{};
    NmbPassAttachment rawStencil{};
    bool colorUnused[8] = {};
    bool colorLoadDontCare[8] = {};
    uint32_t passW = 0, passH = 0;
    uint32_t drawCount = 0;
    Viewport vp{};
    bool vpSet = false;
    Scissor scissor{};
    uint32_t cullMode = 0;
    uint32_t winding = 0;
    uint32_t stencilRefFront = 0, stencilRefBack = 0;
    float blendColor[4] = {0, 0, 0, 0};
    std::shared_ptr<Buffer> visibility;
    uint32_t visMode = 0;
    uint64_t visOffset = 0;
    bool visFirst = true;

    std::shared_ptr<Buffer> stageBytes(const void* data, size_t len, uint64_t* outOff) {
        if (!ncb || !ncb->queue || !ncb->queue->dev) return nullptr;
        uint64_t alignLen = (len + 63ull) & ~63ull;
        if (alignLen == 0) alignLen = 64;
        if (!bytesSlab || bytesPos + alignLen > bytesSlab->length()) {
            uint64_t sz = std::max<uint64_t>(65536, alignLen);
            std::string why;
            bytesSlab = newBuffer(*ncb->queue->dev->gpu, sz, &why, true);
            bytesPos = 0;
            if (!bytesSlab) {
                setErr(why);
                return nullptr;
            }
        }
        uint64_t off = bytesPos;
        bytesPos += alignLen;
        if (data && len) memcpy(static_cast<uint8_t*>(bytesSlab->contents()) + off, data, len);
        *outOff = off;
        return bytesSlab;
    }

    Bindings buildBindings(int stage, const std::vector<std::pair<uint32_t, std::shared_ptr<Sampler>>>* inlines = nullptr) const {
        Bindings b;
        b.buffers.resize(maxBuf[stage]);
        for (uint32_t i = 0; i < maxBuf[stage]; i++) {
            if (buffers[stage][i].buf) {
                b.buffers[i] = Binding{buffers[stage][i].buf.get(), buffers[stage][i].offset};
            }
        }
        b.textures.resize(maxTex[stage]);
        for (uint32_t i = 0; i < maxTex[stage]; i++) {
            if (textures[stage][i]) b.textures[i] = textures[stage][i].get();
        }
        uint32_t smax = maxSamp[stage];
        if (inlines) {
            for (const auto& p : *inlines) smax = std::max(smax, p.first + 1);
        }
        b.samplers.resize(smax);
        for (uint32_t i = 0; i < maxSamp[stage]; i++) {
            if (samplers[stage][i]) b.samplers[i] = samplers[stage][i].get();
        }
        if (inlines) {
            for (const auto& p : *inlines) {
                if (p.first < b.samplers.size()) b.samplers[p.first] = p.second.get();
            }
        }
        return b;
    }

    void syncPassForDraw(bool first) {
        if (!rawColors[0].texture) return;
        pass.color0 = rawColors[0].texture->tex.get();
        pass.level = uint32_t(rawColors[0].level);
        pass.slice = uint32_t(rawColors[0].slice);
        if (first) {
            pass.load = colorLoadDontCare[0] ? LoadAction::kDontCare : LoadAction(rawColors[0].load);
        } else {
            pass.load = LoadAction::kLoad;
        }
        pass.store = StoreAction(rawColors[0].store);
        for (int i = 0; i < 4; i++) pass.clearColor[i] = rawColors[0].clear[i];

        for (int i = 1; i < 8; i++) {
            ColorAttachment& ca = pass.more[i - 1];
            if (rawColors[i].texture && !colorUnused[i]) {
                ca.texture = rawColors[i].texture->tex.get();
                ca.level = uint32_t(rawColors[i].level);
                ca.slice = uint32_t(rawColors[i].slice);
                if (first) {
                    ca.load = colorLoadDontCare[i] ? LoadAction::kDontCare : LoadAction(rawColors[i].load);
                } else {
                    ca.load = LoadAction::kLoad;
                }
                ca.store = StoreAction(rawColors[i].store);
                for (int k = 0; k < 4; k++) ca.clearColor[k] = rawColors[i].clear[k];
            } else {
                ca.texture = nullptr;
            }
        }
        if (rawDepth.texture) {
            pass.depth = rawDepth.texture->tex.get();
            pass.depthLevel = uint32_t(rawDepth.level);
            pass.depthSlice = uint32_t(rawDepth.slice);
            pass.depthLoad = first ? LoadAction(rawDepth.load) : LoadAction::kLoad;
            pass.depthStore = StoreAction(rawDepth.store);
            pass.clearDepth = rawDepth.clear[0];
        } else {
            pass.depth = nullptr;
        }
        if (rawStencil.texture) {
            pass.stencil = rawStencil.texture->tex.get();
            pass.stencilLoad = first ? LoadAction(rawStencil.load) : LoadAction::kLoad;
            pass.stencilStore = StoreAction(rawStencil.store);
            pass.clearStencil = uint32_t(rawStencil.clear[0]);
        } else {
            pass.stencil = nullptr;
        }
    }
};

// --- Event waiter notification helper -----------------------------------------------------------

void notifyEventWaiters(NmbEvent* ev, uint64_t val) {
    std::vector<NmbEvent::Waiter> fire;
    {
        std::lock_guard<std::mutex> g(ev->lock);
        if (val > ev->value) ev->value = val;
        for (auto it = ev->waiters.begin(); it != ev->waiters.end();) {
            if (ev->value >= it->target) {
                fire.push_back(*it);
                it = ev->waiters.erase(it);
            } else {
                ++it;
            }
        }
        ev->cv.notify_all();
    }
    for (auto& w : fire) {
        if (w.handler) w.handler(w.ctx, val);
    }
}

// --- C API Implementation (all 124 nmb_* symbols) -----------------------------------------------

extern "C" {

const char* nmb_last_error(void) { return gLastError.c_str(); }
const void* nmb_fixture_air(size_t* length) {
    if (length) *length = 0;
    return nullptr;
}
const void* nmb_function_constant_air(size_t* length) {
    if (length) *length = 0;
    return nullptr;
}

NmbDevice* nmb_device_open(const char*, const char* cache) {
    std::string why;
    auto transport = openKernelGpu(&why);
    if (!transport) return fail<NmbDevice>("hakios-metal openKernelGpu: " + why);
    auto gpu = std::make_unique<Gpu>(std::move(transport));
    uint64_t chip = 0;
    gpu->param(kParamChipId, &chip);
    if (!hakios_metal_chip_known(uint32_t(chip))) {
        return fail<NmbDevice>("hakios-metal: unknown chip id " + std::to_string(chip));
    }
    auto* dev = new NmbDevice();
    dev->gpu = std::move(gpu);
    dev->chipId = chip;
    dev->name = "Adreno 610 (hakios-metal)";
    if (cache && *cache) {
        dev->cacheDir = cache;
        setenv("HAKIOS_METAL_CACHE", cache, 0);
    }
    fprintf(stderr, "hakios-metal-bridge: opened chip 0x%llx gmem=%d\n",
            (unsigned long long)chip, int(gmemEnabled()));
    return dev;
}

void nmb_device_release(NmbDevice* d) { hmLog("hm-bridge: dev_rel"); delete d; }

size_t nmb_device_name(const NmbDevice* d, char* out, size_t size) {
    return copyStr(d ? d->name : std::string(), out, size);
}

uint64_t nmb_device_max_buffer_length(const NmbDevice* d) {
    return d ? d->maxBuffer : 0;
}

bool nmb_device_work_stats(const NmbDevice*, uint64_t out[10]) {
    if (!out) return false;
    memset(out, 0, 10 * sizeof(uint64_t));
    out[0] = gPipeMakes.load();
    out[1] = gPipeTotalUs.load();
    out[2] = gPipeMaxUs.load();
    out[4] = gPipeFailed.load();
    out[6] = gWarnCount.load();
    auto& cs = compileStats();
    out[7] = cs.hitsCache.load() + cs.hitsSeed.load();
    out[8] = cs.misses.load();
    out[9] = cs.written.load();
    return true;
}

bool nmb_device_shader_cache_stats(const NmbDevice*, struct NmbShaderCacheStats* s) {
    if (!s) return false;
    memset(s, 0, sizeof(*s));
    auto& cs = compileStats();
    s->hits = cs.hitsCache.load() + cs.hitsSeed.load();
    s->misses = cs.misses.load();
    s->writes = cs.written.load();
    s->write_failures = cs.saveFailed.load();
    return true;
}

size_t nmb_last_warning(char* out, size_t size) { return copyStr(gLastWarning, out, size); }
size_t nmb_take_message(char* out, size_t size) {
    std::string note;
    if (takeCacheNote(&note)) return copyStr(note, out, size);
    if (out && size) out[0] = '\0';
    return 0;
}
size_t nmb_device_work_counts_delta(const NmbDevice*, char* out, size_t size) {
    if (out && size) out[0] = '\0';
    return 0;
}

bool nmb_device_max_threads_per_threadgroup(const NmbDevice*, uint64_t out[3]) {
    if (!out) return false;
    out[0] = 1024; out[1] = 1024; out[2] = 64;
    return true;
}

const char* nmb_device_answer_selector(size_t index, uint32_t* kind) {
    constexpr size_t N = sizeof(kAnswers) / sizeof(kAnswers[0]);
    if (index >= N) return nullptr;
    if (kind) *kind = kAnswers[index].kind;
    return kAnswers[index].selector;
}

bool nmb_device_answer(const NmbDevice*, const char* selector, uint64_t arg, uint64_t* out) {
    if (!selector || !out) return false;
    trace13(selector, arg, 0);
    if (!strcmp(selector, "supportsFamily:")) {
        // Matches NativeMetalObjects.rs TARGET_FAMILIES: Apple1..Apple3, Common1..Common2
        *out = (arg == 1001 || arg == 1002 || arg == 1003 || arg == 3001 || arg == 3002) ? 1 : 0;
        return true;
    }
    if (!strcmp(selector, "minimumLinearTextureAlignmentForPixelFormat:")) {
        *out = 256;
        return true;
    }
    if (!strcmp(selector, "supportsPrimitiveType:")) {
        *out = (arg <= 4) ? 1 : 0;
        return true;
    }
    if (!strcmp(selector, "supportsTextureSampleCount:")) {
        *out = (arg == 1) ? 1 : 0;
        return true;
    }
    for (const auto& a : kAnswers) {
        if (!strcmp(selector, a.selector)) {
            *out = a.value;
            return true;
        }
    }
    static std::atomic<int> missLog{0};
    if (missLog++ < 15) hmLog("hm-bridge: answer miss '%s' arg=%llu", selector, (unsigned long long)arg);
    setErr(std::string("no answer for ") + selector);
    return false;
}

size_t nmb_device_vendor_name(const NmbDevice*, char* out, size_t size) {
    return copyStr("Hakios", out, size);
}

size_t nmb_device_family_waivers(const NmbDevice*, char* out, size_t size) {
    if (out && size) out[0] = '\0';
    return 0;
}

uint64_t nmb_device_linear_bytes_per_row(const NmbDevice*, uint64_t format, uint64_t width) {
    trace13("linear_bpr", format, width);
    const FormatInfo* fi = nullptr;
    if (!isValidPixelFormat(format, &fi) || width == 0) {
        hmLog("hm-bridge: linear_bpr=0 fmt=%llu w=%llu", (unsigned long long)format, (unsigned long long)width);
        return 0;
    }
    uint64_t bpr = ((width + fi->blockW - 1) / fi->blockW) * fi->bytesPerPixel;
    return (bpr + 63ull) & ~63ull;
}

// --- Binary Archives (stub) ---------------------------------------------------------------------

NmbBinaryArchive* nmb_binary_archive_new(NmbDevice* d, const char* path) {
    trace13("binarch_new", path ? 1 : 0, 0);
    if (!d) return nullptr;
    auto* a = new NmbBinaryArchive();
    a->dev = d;
    if (path) a->path = path;
    return a;
}
void nmb_binary_archive_release(NmbBinaryArchive* a) { trace13("binarch_rel", 0, 0); delete a; }
bool nmb_binary_archive_serialize(NmbBinaryArchive*, const char*) { return true; }
bool nmb_binary_archive_add_render(NmbBinaryArchive*, const struct NmbRenderPipelineDescriptor*) { return true; }
bool nmb_binary_archive_add_compute(NmbBinaryArchive*, NmbFunction*) { return true; }
bool nmb_binary_archive_add_compute_descriptor(NmbBinaryArchive*, const struct NmbComputePipelineDescriptor*) { return true; }

// --- Buffers ------------------------------------------------------------------------------------

NmbBuffer* nmb_buffer_new(NmbDevice* d, uint64_t length, uint64_t, const void* bytes) {
    if (!d) return fail<NmbBuffer>("null device");
    if (length >= (1ull << 20)) hmLog("hm-bridge: buf_new BIG len=%llu", (unsigned long long)length);
    trace13("buf_new", length, 0);
    std::string why;
    auto buf = newAppBuffer(*d->gpu, length ? length : 16, &why);
    if (!buf) return fail<NmbBuffer>(why);
    if (bytes && length) memcpy(buf->contents(), bytes, size_t(length));
    auto* nb = new NmbBuffer();
    nb->dev = d;
    nb->buf = std::move(buf);
    nb->logicalLen = length;
    return nb;
}

NmbBuffer* nmb_buffer_new_no_copy(NmbDevice* d, void* pointer, uint64_t length, uint64_t) {
    if (!d || !pointer || !length) return fail<NmbBuffer>("invalid no-copy buffer args");
    trace13("no_copy", length, uintptr_t(pointer));
    const uint64_t page = 16384;
    const uintptr_t addr = uintptr_t(pointer);
    const uintptr_t base = addr & ~(page - 1);
    const uint64_t off = uint64_t(addr - base);
    const uint64_t span = (off + length + page - 1) & ~(page - 1);
    static std::atomic<int> ulog_pre{0};
    if (ulog_pre++ < 10) hmLog("hm-trace: userptr BEGIN #%d ptr=%p len=%llu span=%llu", ulog_pre.load(), pointer, (unsigned long long)length, (unsigned long long)span);
    int err = 0;
    auto bo = d->gpu->userptrBo(reinterpret_cast<void*>(base), span, false, &err);
    if (!bo) {
        static std::atomic<int> ulog{0};
        if (ulog++ < 10) hmLog("hm-bridge: userptr failed ptr=%p len=%llu errno=%d", pointer, (unsigned long long)length, err);
        return fail<NmbBuffer>("kRedwoodUserptr failed errno=" + std::to_string(err));
    }
    auto* nb = new NmbBuffer();
    nb->dev = d;
    nb->buf = std::make_shared<Buffer>(std::move(bo), span);
    nb->noCopy = true;
    nb->origOffset = off;
    nb->logicalLen = length;
    static std::atomic<int> ncp{0};
    int cid = ++ncp;
    if (cid <= 8) hmLog("hm-bridge: no_copy #%d ptr=%p len=%llu -> span=%llu off=%llu",
                        cid, pointer, (unsigned long long)length, (unsigned long long)span, (unsigned long long)off);
    return nb;
}

void nmb_buffer_release(NmbBuffer* b) { trace13("buf_rel", b ? b->logicalLen : 0, 0); delete b; }
void* nmb_buffer_contents(const NmbBuffer* b) {
    if (!b || !b->buf) return nullptr;
    return static_cast<uint8_t*>(b->buf->contents()) + b->origOffset;
}
uint64_t nmb_buffer_length(const NmbBuffer* b) { return b ? b->logicalLen : 0; }
uint64_t nmb_buffer_gpu_address(const NmbBuffer* b) {
    return (b && b->buf) ? b->buf->gpuAddress() + b->origOffset : 0;
}
uint64_t nmb_buffer_set_purgeable_state(const NmbBuffer*, uint64_t state) {
    return state ? state : 2;  // MTLPurgeableStateNonVolatile
}

// --- Heaps --------------------------------------------------------------------------------------

NmbHeap* nmb_heap_new(NmbDevice* d, uint64_t type, uint64_t size, uint64_t options) {
    if (!d) return fail<NmbHeap>("null device");
    auto* h = new NmbHeap();
    h->dev = d; h->type = type; h->size = size; h->options = options;
    return h;
}
void nmb_heap_release(NmbHeap* h) { delete h; }
uint64_t nmb_heap_size(const NmbHeap* h) { return h ? h->size : 0; }
uint64_t nmb_heap_used_size(const NmbHeap* h) { return h ? h->used : 0; }
uint64_t nmb_heap_allocated_size(const NmbHeap* h) { return h ? h->size : 0; }
uint64_t nmb_heap_max_available_size(const NmbHeap* h, uint64_t) {
    if (!h) return 0;
    return h->size > h->used ? h->size - h->used : 0;
}
uint64_t nmb_heap_set_purgeable_state(const NmbHeap*, uint64_t state) { return state ? state : 2; }
NmbBuffer* nmb_heap_new_buffer(const NmbHeap* h, uint64_t length, uint64_t options, uint64_t) {
    if (!h) return nullptr;
    return nmb_buffer_new(h->dev, length, options, nullptr);
}
NmbTexture* nmb_heap_new_texture(const NmbHeap* h, const struct NmbTextureDescriptor* td, uint64_t) {
    if (!h || !td) return nullptr;
    return nmb_texture_new(h->dev, td);
}

// --- Textures -----------------------------------------------------------------------------------

NmbTexture* nmb_texture_new(NmbDevice* d, const struct NmbTextureDescriptor* td) {
    if (!d || !td) return fail<NmbTexture>("null device/desc");
    TextureDesc desc = toTextureDesc(*td);
    std::string why;
    auto tex = Texture::make(*d->gpu, desc, &why);
    if (!tex && desc.memoryless) {
        // Fallback: allocate normal backing when memoryless constraint isn't met (e.g. sysmem / mip / samples / usage)
        desc.memoryless = false;
        std::string why2;
        tex = Texture::make(*d->gpu, desc, &why2);
        if (!tex) why = why2;
    }
    if (!tex) {
        static std::atomic<int> logged{0};
        if (logged++ < 20) hmLog("hm-bridge: tex_new refused t=%llu fmt=%llu %llux%llu lv=%llu s=%llu u=%llu opt=0x%llx: %s",
                                 (unsigned long long)td->type, (unsigned long long)td->format,
                                 (unsigned long long)td->width, (unsigned long long)td->height,
                                 (unsigned long long)td->levels, (unsigned long long)td->samples,
                                 (unsigned long long)td->usage, (unsigned long long)td->options, why.c_str());
        return fail<NmbTexture>(why);
    }
    auto* nt = new NmbTexture();
    nt->dev = d; nt->tex = std::move(tex); nt->desc = *td;
    static std::atomic<int> tn{0};
    int tid = ++tn;
    if (tid <= 25) hmLog("hm-bridge: tex_new #%d fmt=%llu %llux%llu lv=%llu t=%llu",
                         tid, (unsigned long long)td->format, (unsigned long long)td->width, (unsigned long long)td->height,
                         (unsigned long long)td->levels, (unsigned long long)td->type);
    if (tid == 13) gAfter13.store(0);
    else trace13("tex_new", td->format, td->width);
    return nt;
}

NmbTexture* nmb_texture_new_on_buffer(NmbBuffer* b, const struct NmbTextureDescriptor* td, uint64_t offset, uint64_t bytes_per_row, bool) {
    if (!b || !td) return fail<NmbTexture>("null buffer/desc");
    trace13("overBuf", td->format, td->width);
    const uint64_t bpr = bytes_per_row & 0x7fffffffull;
    const bool isSpesUbwc = (bytes_per_row & 0x80000000ull) != 0 ||
                            (bpr == 5056 && td->width == 1125 && td->height == 2436) ||
                            (bpr == 10432 && td->width == 2436 && td->height == 1125);
    static std::atomic<int> ob_pre{0};
    if (ob_pre++ < 12) hmLog("hm-trace: overBuf BEGIN #%d ubwc=%d fmt=%llu %llux%llu off=%llu bpr=%llu",
                             ob_pre.load(), int(isSpesUbwc), (unsigned long long)td->format,
                             (unsigned long long)td->width, (unsigned long long)td->height,
                             (unsigned long long)offset, (unsigned long long)bpr);
    TextureDesc desc = toTextureDesc(*td);
    std::string why;
    auto tex = isSpesUbwc
                   ? Texture::overUbwcBuffer(b->buf, b->origOffset + offset, desc, &why)
                   : Texture::overBuffer(b->buf, b->origOffset + offset, bpr, desc, &why);
    if (!tex) {
        hmLog("hm-bridge: overBuf fail ubwc=%d fmt=%llu %llux%llu off=%llu bpr=%llu: %s",
              int(isSpesUbwc), (unsigned long long)td->format, (unsigned long long)td->width, (unsigned long long)td->height,
              (unsigned long long)offset, (unsigned long long)bpr, why.c_str());
        return fail<NmbTexture>(why);
    }
    auto* nt = new NmbTexture();
    nt->dev = b->dev; nt->tex = std::move(tex); nt->desc = *td; nt->ubwcTagged = isSpesUbwc;
    static std::atomic<int> ob{0};
    int obid = ++ob;
    if (obid <= 12 || td->width >= 1000) {
        hmLog("hm-bridge: overBuf #%d ok fmt=%llu %llux%llu bpr=%llu ubwc=%d",
              obid, (unsigned long long)td->format, (unsigned long long)td->width, (unsigned long long)td->height,
              (unsigned long long)bpr, int(isSpesUbwc));
    }
    return nt;
}

NmbTexture* nmb_texture_new_on_iosurface(NmbBuffer* b, const struct NmbTextureDescriptor* td, uint64_t offset, uint64_t bytes_per_row,
                                         bool, const struct NmbSurfaceYCbCr* ycbcr) {
    if (!b || !td) return fail<NmbTexture>("null buffer/desc");
    const uint64_t bpr = bytes_per_row & 0x7fffffffull;
    if (ycbcr && td->format == 500) {
        // YCbCr8_420_2P: overBuffer handles single-plane; Stage 5 wires full two-plane wrapSurface
        TextureDesc desc = toTextureDesc(*td);
        desc.format = PixelFormat::kYCbCr8_420_2P;
        std::string why;
        auto tex = Texture::overBuffer(b->buf, b->origOffset + offset, bpr, desc, &why);
        if (tex) {
            auto* nt = new NmbTexture();
            nt->dev = b->dev; nt->tex = std::move(tex); nt->desc = *td;
            return nt;
        }
        return fail<NmbTexture>(why);
    }
    return nmb_texture_new_on_buffer(b, td, offset, bytes_per_row, true);
}

void nmb_texture_note_surface_seed(const NmbTexture* t, uint32_t seed) {
    if (t) const_cast<NmbTexture*>(t)->surfaceSeed = seed;
}

NmbTexture* nmb_texture_new_linear(NmbBuffer* b, const struct NmbTextureDescriptor* td, uint64_t offset, uint64_t bytes_per_row, uint64_t) {
    trace13("tex_linear", td ? td->format : 0, bytes_per_row);
    return nmb_texture_new_on_buffer(b, td, offset, bytes_per_row, false);
}

NmbTexture* nmb_texture_new_view(NmbTexture* parent, uint64_t format, uint64_t kind, const uint64_t levels[2], const uint64_t slices[2], bool whole) {
    if (!parent || !parent->tex) return fail<NmbTexture>("null parent texture");
    trace13("tex_view", format, kind);
    uint32_t bl = whole ? 0 : uint32_t(levels ? levels[0] : 0);
    uint32_t nl = whole ? parent->tex->levels() : uint32_t(levels ? levels[1] : 1);
    uint32_t bs = whole ? 0 : uint32_t(slices ? slices[0] : 0);
    uint32_t ns = whole ? parent->tex->depth() : uint32_t(slices ? slices[1] : 1);
    TextureType ty = whole ? parent->tex->type() : TextureType(kind);
    std::string why;
    auto v = Texture::view(parent->tex, PixelFormat(format), ty, bl, nl, bs, ns, &why);
    if (!v) return fail<NmbTexture>(why);
    auto* nt = new NmbTexture();
    nt->dev = parent->dev;
    nt->tex = std::move(v);
    nt->desc = parent->desc;
    nt->desc.format = format;
    nt->desc.type = uint64_t(ty);
    nt->desc.levels = nl;
    nt->desc.array_length = ns;
    return nt;
}

uint64_t nmb_texture_set_purgeable_state(const NmbTexture*, uint64_t state) { return state ? state : 2; }
void nmb_texture_release(NmbTexture* t) { trace13("tex_rel", t ? t->desc.format : 0, 0); delete t; }

void nmb_texture_describe(const NmbTexture* t, struct NmbTextureDescriptor* out) {
    if (t && out) *out = t->desc;
}

bool nmb_texture_replace(NmbTexture* t, const uint64_t region[6], uint64_t level, uint64_t slice, const void* bytes,
                         uint64_t bytes_per_row, uint64_t bytes_per_image, uint64_t) {
    if (!t || !t->tex || !region || !bytes) return false;
    trace13("tex_replace", t->desc.format, region[3]);
    std::string why;
    bool ok = (region[5] > 1 || slice > 0)
                  ? t->tex->replaceSlices(uint32_t(level), uint32_t(region[0]), uint32_t(region[1]), uint32_t(slice + region[2]),
                                          uint32_t(region[3]), uint32_t(region[4]), uint32_t(region[5]), bytes, bytes_per_row, bytes_per_image, &why)
                  : t->tex->replace(uint32_t(level), uint32_t(region[0]), uint32_t(region[1]),
                                    uint32_t(region[3]), uint32_t(region[4]), bytes, bytes_per_row, &why);
    if (!ok) {
        hmLog("hm-bridge: tex_replace fail fmt=%llu %llux%llu lv=%llu: %s",
              (unsigned long long)t->desc.format, (unsigned long long)region[3], (unsigned long long)region[4],
              (unsigned long long)level, why.c_str());
        setErr(why);
    }
    return ok;
}

bool nmb_texture_get_bytes(const NmbTexture* t, void* bytes, uint64_t bytes_per_row, uint64_t bytes_per_image, uint64_t,
                           const uint64_t region[6], uint64_t level, uint64_t slice) {
    if (!t || !t->tex || !region || !bytes) return false;
    trace13("tex_replace", t->desc.format, region[3]);
    std::string why;
    bool ok = (region[5] > 1 || slice > 0)
                  ? t->tex->readSlices(uint32_t(level), uint32_t(region[0]), uint32_t(region[1]), uint32_t(slice + region[2]),
                                       uint32_t(region[3]), uint32_t(region[4]), uint32_t(region[5]), bytes, bytes_per_row, bytes_per_image, &why)
                  : t->tex->read(uint32_t(level), uint32_t(region[0]), uint32_t(region[1]),
                                 uint32_t(region[3]), uint32_t(region[4]), bytes, bytes_per_row, &why);
    if (!ok) setErr(why);
    return ok;
}

// --- Libraries & Functions ----------------------------------------------------------------------

NmbLibrary* nmb_library_new(NmbDevice* d, const void* bytes, size_t length, bool air) {
    if (!d || !bytes || !length) return fail<NmbLibrary>("invalid library");
    static std::atomic<int> lbn{0};
    int lid = ++lbn;
    const uint8_t* p8 = static_cast<const uint8_t*>(bytes);
    uint32_t m0 = length >= 4 ? (uint32_t(p8[0]) << 24 | uint32_t(p8[1]) << 16 | uint32_t(p8[2]) << 8 | p8[3]) : 0;
    trace13("lib_new", length, air ? 1 : 0);
    auto* lib = new NmbLibrary();
    lib->dev = d;
    lib->data.assign(p8, p8 + length);
    lib->isBareAir = air;
    if (!air) {
        if (!lib->parsed.parse(lib->data.data(), lib->data.size())) {
            std::string why = lib->parsed.why();
            hmLog("hm-bridge: lib #%d len=%zu magic=0x%08x PARSE FAIL: %s", lid, length, m0, why.c_str());
            delete lib;
            return fail<NmbLibrary>("metallib parse failed: " + why);
        }
        size_t maxName = 0;
        for (const auto& f : lib->parsed.functions()) {
            lib->names.push_back(f.name);
            maxName = std::max(maxName, f.name.size());
        }
        if (lid <= 8) {
            hmLog("hm-bridge: lib #%d len=%zu magic=0x%08x fns=%zu maxName=%zu n0=%s n1=%s n2=%s",
                  lid, length, m0, lib->names.size(), maxName,
                  lib->names.size() > 0 ? lib->names[0].c_str() : "-",
                  lib->names.size() > 1 ? lib->names[1].c_str() : "-",
                  lib->names.size() > 2 ? lib->names[2].c_str() : "-");
        }
    } else {
        lib->names.push_back("main");
        if (lid <= 8) hmLog("hm-bridge: lib #%d len=%zu BARE AIR", lid, length);
    }
    return lib;
}

void nmb_library_release(NmbLibrary* l) {
    trace13("lib_rel", l ? l->data.size() : 0, l ? l->names.size() : 0);
    delete l;
}
uint32_t nmb_library_function_count(const NmbLibrary* l) {
    uint32_t n = l ? uint32_t(l->names.size()) : 0;
    trace13("lib_fcount", n, l ? l->data.size() : 0);
    return n;
}
size_t nmb_library_function_name(const NmbLibrary* l, uint32_t index, char* out, size_t size) {
    if (!l || index >= l->names.size()) return 0;
    if (index < 3) trace13("lib_fname", index, l->names[index].size());
    return copyStr(l->names[index], out, size);
}

NmbFunction* nmb_function_new_specialized(NmbLibrary* l, const char* name, const struct NmbConstant* constants, uint32_t count) {
    if (!l || !name) return fail<NmbFunction>("null library/name");
    trace13("fn_new", count, 0);
    auto* fn = new NmbFunction();
    fn->dev = l->dev;
    fn->name = name;
    if (l->isBareAir) {
        fn->bitcode = l->data;
        fn->type = 3;  // default kernel
    } else {
        const MetalFunction* mf = l->parsed.find(name);
        if (!mf) {
            delete fn;
            return fail<NmbFunction>(std::string("function not found: ") + name);
        }
        const uint8_t* bc = nullptr;
        uint64_t bclen = 0;
        if (!l->parsed.bitcode(*mf, &bc, &bclen) || !bc || !bclen) {
            delete fn;
            return fail<NmbFunction>(std::string("no bitcode for ") + name);
        }
        fn->bitcode.assign(bc, bc + bclen);
        fn->type = uint64_t(mf->type) + 1;  // 0->1 VS, 1->2 FS, 2->3 Kernel
    }
    if (constants && count) {
        for (uint32_t i = 0; i < count; i++) {
            FunctionConstant fc{};
            fillFunctionConstant(constants[i], &fc);
            fn->constants.push_back(fc);
        }
    }
    return fn;
}

NmbFunction* nmb_function_new(NmbLibrary* l, const char* name) {
    return nmb_function_new_specialized(l, name, nullptr, 0);
}
void nmb_function_release(NmbFunction* f) { trace13("fn_rel", f ? f->type : 0, 0); delete f; }
uint64_t nmb_function_type(const NmbFunction* f) { return f ? f->type : 0; }

// --- Pipelines ----------------------------------------------------------------------------------

NmbComputePipeline* nmb_compute_pipeline_new(NmbDevice* d, NmbFunction* f) {
    if (!d || !f) return fail<NmbComputePipeline>("null device/function");
    trace13("cpipe_new", 0, 0);
    const uint64_t t0 = nowUs();
    std::string why;
    auto ck = compileAir(f->bitcode.data(), f->bitcode.size(), &why, f->constants);
    const uint64_t dt = nowUs() - t0;
    gPipeMakes++;
    gPipeTotalUs += dt;
    for (uint64_t prev = gPipeMaxUs.load(); dt > prev && !gPipeMaxUs.compare_exchange_weak(prev, dt);) {}
    if (!ck) {
        gPipeFailed++;
        return fail<NmbComputePipeline>("compute compile failed: " + why);
    }
    auto* p = new NmbComputePipeline();
    p->dev = d;
    p->kernel = std::shared_ptr<CompiledKernel>(std::move(ck));
    for (const auto& is : p->kernel->inlineSamplers) {
        p->inlineSamplers.emplace_back(is.first, std::make_shared<Sampler>(is.second));
    }
    return p;
}

NmbComputePipeline* nmb_compute_pipeline_new_with_options(NmbDevice* d, NmbFunction* f, const struct NmbPipelineOptions*) {
    return nmb_compute_pipeline_new(d, f);
}
NmbComputePipeline* nmb_compute_pipeline_new_with_descriptor(NmbDevice* d, const struct NmbComputePipelineDescriptor* desc, const struct NmbPipelineOptions*) {
    if (!desc) return fail<NmbComputePipeline>("null compute descriptor");
    return nmb_compute_pipeline_new(d, desc->function);
}
void nmb_compute_pipeline_release(NmbComputePipeline* p) { delete p; }
uint64_t nmb_compute_pipeline_max_threads(const NmbComputePipeline* p) {
    return (p && p->kernel) ? std::max<uint64_t>(p->kernel->kernel.maxThreads, 64) : 0;
}
uint64_t nmb_compute_pipeline_execution_width(const NmbComputePipeline* p) {
    return (p && p->kernel && p->kernel->kernel.doubleThreadsize) ? 128 : 64;
}

NmbRenderPipeline* nmb_render_pipeline_new(NmbDevice* d, const struct NmbRenderPipelineDescriptor* desc) {
    if (!d || !desc || !desc->vertex) return fail<NmbRenderPipeline>("invalid render pipeline desc");
    static std::atomic<int> rpn{0};
    int id = ++rpn;
    if (id <= 20) hmLog("hm-bridge: rpipe #%d vs=%s fs=%s c0=%llu", id, desc->vertex->name.c_str(),
                        desc->fragment ? desc->fragment->name.c_str() : "null", (unsigned long long)desc->colors[0].format);
    const uint64_t t0 = nowUs();
    std::string why;
    auto vs = compileStage(desc->vertex->bitcode.data(), desc->vertex->bitcode.size(), &why, desc->vertex->constants, 0);
    if (!vs) {
        gPipeFailed++;
        hmLog("hm-bridge: vs fail (%s): %s", desc->vertex->name.c_str(), why.c_str());
        return fail<NmbRenderPipeline>("vs compile failed (" + desc->vertex->name + "): " + why);
    }
    std::shared_ptr<CompiledStage> fs;
    if (desc->fragment) {
        auto fsU = compileStage(desc->fragment->bitcode.data(), desc->fragment->bitcode.size(), &why, desc->fragment->constants, vs->stage.k.numSsbos);
        if (!fsU) {
            gPipeFailed++;
            hmLog("hm-bridge: fs fail (%s): %s", desc->fragment->name.c_str(), why.c_str());
            return fail<NmbRenderPipeline>("fs compile failed (" + desc->fragment->name + "): " + why);
        }
        fs = std::shared_ptr<CompiledStage>(std::move(fsU));
    } else {
        fs = getNullFsStage(&why);
        if (!fs) {
            gPipeFailed++;
            return fail<NmbRenderPipeline>("null fs failed: " + why);
        }
    }
    const PixelFormat c0fmt = desc->colors[0].format ? PixelFormat(desc->colors[0].format) : PixelFormat::kBGRA8Unorm;
    auto prog = linkProgram(std::shared_ptr<CompiledStage>(std::move(vs)), fs, c0fmt, &why);
    const uint64_t dt = nowUs() - t0;
    gPipeMakes++;
    gPipeTotalUs += dt;
    for (uint64_t prev = gPipeMaxUs.load(); dt > prev && !gPipeMaxUs.compare_exchange_weak(prev, dt);) {}
    if (!prog) {
        gPipeFailed++;
        hmLog("hm-bridge: link fail (%s+%s): %s", desc->vertex->name.c_str(), desc->fragment ? desc->fragment->name.c_str() : "null", why.c_str());
        return fail<NmbRenderPipeline>("link failed: " + why);
    }
    // Apply vertex attributes & layouts
    if (desc->vertex_inputs) {
        for (uint32_t i = 0; i < 31; i++) {
            const auto& a = desc->attributes[i];
            if (a.format != 0) {
                prog->program.vertexDescriptor.attributes[i].format = VertexFormat(a.format);
                prog->program.vertexDescriptor.attributes[i].offset = uint32_t(a.offset);
                prog->program.vertexDescriptor.attributes[i].bufferIndex = uint32_t(a.buffer);
            }
            const auto& l = desc->layouts[i];
            if (l.stride != 0) {
                prog->program.vertexDescriptor.layouts[i].stride = uint32_t(l.stride);
                prog->program.vertexDescriptor.layouts[i].step = VertexStep(l.step_function ? l.step_function : 1);
                prog->program.vertexDescriptor.layouts[i].stepRate = uint32_t(l.step_rate ? l.step_rate : 1);
            }
        }
    }
    // Apply color attachments 0..7 blend state
    for (uint32_t i = 0; i < 8; i++) {
        const auto& c = desc->colors[i];
        ColorBlend& bs = (i == 0) ? prog->program.blend : prog->program.moreBlend[i - 1];
        bs.enabled = c.blending != 0;
        bs.rgbOp = uint32_t(c.rgb_operation);
        bs.alphaOp = uint32_t(c.alpha_operation);
        bs.srcRgb = uint32_t(c.source_rgb);
        bs.dstRgb = uint32_t(c.destination_rgb);
        bs.srcAlpha = uint32_t(c.source_alpha);
        bs.dstAlpha = uint32_t(c.destination_alpha);
        bs.writeMask = uint32_t(c.write_mask);
    }
    prog->program.samples = uint32_t(std::max<uint64_t>(desc->samples, 1));

    auto* rp = new NmbRenderPipeline();
    rp->dev = d;
    rp->prog = std::shared_ptr<CompiledProgram>(std::move(prog));
    for (int i = 0; i < 8; i++) rp->colorFormat[i] = desc->colors[i].format;
    rp->depthFormat = desc->depth_format;
    rp->stencilFormat = desc->stencil_format;
    rp->samples = desc->samples ? desc->samples : 1;
    for (const auto& is : rp->prog->vs->inlineSamplers) {
        rp->vsInlineSamplers.emplace_back(is.first, std::make_shared<Sampler>(is.second));
    }
    for (const auto& is : rp->prog->fs->inlineSamplers) {
        rp->fsInlineSamplers.emplace_back(is.first, std::make_shared<Sampler>(is.second));
    }
    return rp;
}

NmbRenderPipeline* nmb_render_pipeline_new_with_options(NmbDevice* d, const struct NmbRenderPipelineDescriptor* desc, const struct NmbPipelineOptions*) {
    return nmb_render_pipeline_new(d, desc);
}
void nmb_render_pipeline_release(NmbRenderPipeline* p) { trace13("rpipe_rel", 0, 0); delete p; }

// --- Samplers & DepthStencil --------------------------------------------------------------------

NmbSampler* nmb_sampler_new(NmbDevice* d, const struct NmbSamplerDescriptor* desc) {
    if (!d || !desc) return fail<NmbSampler>("null device/desc");
    trace13("samp_new", desc->min_filter, desc->s_address);
    SamplerDesc sd{};
    sd.minFilter = uint32_t(desc->min_filter);
    sd.magFilter = uint32_t(desc->mag_filter);
    sd.mipFilter = uint32_t(desc->mip_filter);
    sd.sAddress = uint32_t(desc->s_address);
    sd.tAddress = uint32_t(desc->t_address);
    sd.rAddress = uint32_t(desc->r_address);
    sd.borderColor = uint32_t(desc->border_color);
    sd.normalizedCoordinates = desc->normalized != 0;
    sd.maxAnisotropy = uint32_t(std::max<uint64_t>(desc->max_anisotropy, 1));
    sd.compareFunction = uint32_t(desc->compare);
    sd.lodMinClamp = desc->lod_min;
    sd.lodMaxClamp = desc->lod_max > 0.0f ? desc->lod_max : 16.0f;
    Sampler s{};
    std::string why;
    if (!makeSampler(sd, &s, &why)) return fail<NmbSampler>(why);
    static std::atomic<int> sp{0};
    if (sp++ < 12) hmLog("hm-bridge: samp #%d min=%llu mag=%llu mip=%llu addr=%llu,%llu norm=%llu cmp=%llu bc=%llu",
                         sp.load(), (unsigned long long)desc->min_filter, (unsigned long long)desc->mag_filter,
                         (unsigned long long)desc->mip_filter, (unsigned long long)desc->s_address,
                         (unsigned long long)desc->t_address, (unsigned long long)desc->normalized,
                         (unsigned long long)desc->compare, (unsigned long long)desc->border_color);
    auto* ns = new NmbSampler();
    ns->dev = d;
    ns->sampler = std::make_shared<Sampler>(s);
    return ns;
}
void nmb_sampler_release(NmbSampler* s) { delete s; }

NmbDepthStencil* nmb_depth_stencil_new(NmbDevice*, const struct NmbDepthStencilDescriptor* desc) {
    if (!desc) return fail<NmbDepthStencil>("null depth-stencil desc");
    trace13("ds_new", desc->compare, desc->write);
    auto* ds = new NmbDepthStencil();
    ds->depth.compare = uint32_t(desc->compare);
    ds->depth.write = desc->write != 0;
    auto fillFace = [](const NmbStencil& in, StencilFace& out) {
        out.compare = uint32_t(in.compare);
        out.stencilFail = uint32_t(in.failure);
        out.depthFail = uint32_t(in.depth_failure);
        out.pass = uint32_t(in.pass);
        out.readMask = in.read_mask;
        out.writeMask = in.write_mask;
    };
    fillFace(desc->front, ds->stencil.front);
    fillFace(desc->back, ds->stencil.back);
    ds->stencil.enabled = (desc->front.compare != 7 || desc->front.pass != 0 || desc->front.failure != 0 || desc->front.depth_failure != 0 ||
                           desc->back.compare != 7 || desc->back.pass != 0 || desc->back.failure != 0 || desc->back.depth_failure != 0);
    return ds;
}
void nmb_depth_stencil_release(NmbDepthStencil* ds) { delete ds; }

// --- Queues & Command Buffers -------------------------------------------------------------------

NmbQueue* nmb_queue_new(NmbDevice* d) {
    if (!d) return fail<NmbQueue>("null device");
    std::string why;
    auto q = CommandQueue::make(*d->gpu, &why);
    if (!q) return fail<NmbQueue>(why);
    auto* nq = new NmbQueue();
    nq->dev = d;
    nq->q = std::shared_ptr<CommandQueue>(std::move(q));
    return nq;
}
void nmb_queue_release(NmbQueue* q) { trace13("queue_rel", 0, 0); delete q; }

NmbCommandBuffer* nmb_command_buffer_new(NmbQueue* q) {
    if (!q || !q->q) return fail<NmbCommandBuffer>("null queue");
    trace13("cb_new", 0, 0);
    static std::atomic<int> cbn{0};
    int id = ++cbn;
    if (id <= 10) hmLog("hm-bridge: cb_new #%d", id);
    auto* ncb = new NmbCommandBuffer();
    ncb->queue = q;
    ncb->cb = q->q->commandBuffer();
    ncb->cb->setGmem(gmemEnabled());
    ncb->cb->setSkipRefused(true);
    return ncb;
}
void nmb_command_buffer_release(NmbCommandBuffer* cb) {
    if (!cb) return;
    static std::atomic<int> cr{0};
    if (cr++ < 6) hmLog("hm-bridge: cb_rel committed=%d draws=%u", int(cb->committed), cb->cb ? cb->cb->counts().draws : 0u);
    cb->release();
}

int nmb_command_buffer_uses_buffer(const NmbCommandBuffer*, const NmbBuffer*) { return -1; }
int nmb_command_buffer_uses_texture(const NmbCommandBuffer*, const NmbTexture*) { return -1; }

bool nmb_command_buffer_on_completed(NmbCommandBuffer* cb, void (*handler)(void*), void* ctx) {
    if (!cb || !handler) return false;
    std::lock_guard<std::mutex> g(cb->lock);
    cb->completedHandlers.emplace_back(handler, ctx);
    return true;
}

bool nmb_command_buffer_on_scheduled(NmbCommandBuffer* cb, void (*handler)(void*), void* ctx) {
    if (!cb || !handler) return false;
    std::lock_guard<std::mutex> g(cb->lock);
    cb->scheduledHandlers.emplace_back(handler, ctx);
    return true;
}

bool nmb_command_buffer_commit(NmbCommandBuffer* cb) {
    if (!cb || !cb->cb) return false;
    // Wait for any events requested prior to commit
    for (auto& [ev, val] : cb->waitEvents) {
        nmb_shared_event_wait(ev, val, 2000);
    }
    std::vector<std::pair<void (*)(void*), void*>> sched;
    {
        std::lock_guard<std::mutex> g(cb->lock);
        cb->committed = true;
        cb->gpuStartUs = nowUs();
        sched = cb->scheduledHandlers;
    }
    for (auto& [fn, ctx] : sched) fn(ctx);
    cb->retain();
    cb->cb->addCompletedHandler([cb](CommandBuffer& inner) {
        std::vector<std::pair<void (*)(void*), void*>> done;
        std::vector<std::pair<NmbEvent*, uint64_t>> sigs;
        {
            std::lock_guard<std::mutex> g(cb->lock);
            cb->gpuEndUs = nowUs();
            if (inner.status() == CommandBuffer::kError) {
                cb->failed = true;
                cb->err = inner.error();
            }
            done = cb->completedHandlers;
            sigs = cb->signalEvents;
        }
        for (auto& [ev, val] : sigs) notifyEventWaiters(ev, val);
        for (auto& [fn, ctx] : done) fn(ctx);
        cb->release();
    });
    static std::atomic<int> clog_pre{0};
    if (clog_pre++ < 12) hmLog("hm-trace: cb->commit() BEGIN #%d draws=%u", clog_pre.load(), cb->cb->counts().draws);
    cb->cb->commit();
    static std::atomic<int> clog{0};
    if (clog++ < 10) hmLog("hm-bridge: cb commit #%d", clog.load());
    return true;
}

bool nmb_command_buffer_wait_scheduled(NmbCommandBuffer* cb) {
    if (!cb || !cb->cb) return false;
    return cb->cb->waitUntilScheduled(5000000000ll);
}

int nmb_command_buffer_wait(NmbCommandBuffer* cb, uint64_t tmo) {
    static std::atomic<int> cw{0};
    if (cw++ < 6) hmLog("hm-bridge: cb_wait tmo=%llu committed=%d", (unsigned long long)tmo, cb ? int(cb->committed) : -1);
    if (!cb || !cb->cb) return 1;
    cb->cb->waitUntilCompleted();
    return 0;
}

uint64_t nmb_command_buffer_status(const NmbCommandBuffer* cb) {
    if (!cb || !cb->cb) return 5;
    switch (cb->cb->status()) {
    case CommandBuffer::kNotEnqueued: return 0;
    case CommandBuffer::kEnqueued: return 1;
    case CommandBuffer::kCommitted: return 2;
    case CommandBuffer::kScheduled: return 3;
    case CommandBuffer::kCompleted: return 4;
    case CommandBuffer::kError: return 5;
    }
    return 5;
}

size_t nmb_command_buffer_error(const NmbCommandBuffer* cb, char* out, size_t size) {
    if (!cb) return 0;
    return copyStr(cb->cb ? cb->cb->error() : cb->err, out, size);
}

double nmb_command_buffer_gpu_time(const NmbCommandBuffer* cb, bool end) {
    if (!cb) return 0.0;
    return double(end ? cb->gpuEndUs : cb->gpuStartUs) * 1e-6;
}

// --- Events & Fences ----------------------------------------------------------------------------

NmbEvent* nmb_event_new(NmbDevice* d, bool shared) {
    auto* ev = new NmbEvent();
    ev->dev = d; ev->shared = shared;
    return ev;
}
void nmb_event_release(NmbEvent* ev) { delete ev; }
uint64_t nmb_shared_event_value(const NmbEvent* ev) {
    if (!ev) return 0;
    std::lock_guard<std::mutex> g(const_cast<NmbEvent*>(ev)->lock);
    return ev->value;
}
bool nmb_shared_event_set_value(NmbEvent* ev, uint64_t val) {
    if (!ev) return false;
    notifyEventWaiters(ev, val);
    return true;
}
bool nmb_shared_event_wait(NmbEvent* ev, uint64_t val, uint64_t timeout_ms) {
    if (!ev) return false;
    std::unique_lock<std::mutex> g(ev->lock);
    if (timeout_ms == 0) {
        ev->cv.wait(g, [&] { return ev->value >= val; });
        return true;
    }
    return ev->cv.wait_for(g, std::chrono::milliseconds(timeout_ms), [&] { return ev->value >= val; });
}
bool nmb_shared_event_notify(NmbEvent* ev, uint64_t val, void (*handler)(void*, uint64_t), void* ctx) {
    if (!ev || !handler) return false;
    uint64_t cur = 0;
    {
        std::lock_guard<std::mutex> g(ev->lock);
        cur = ev->value;
        if (cur < val) {
            ev->waiters.push_back(NmbEvent::Waiter{val, handler, ctx});
            return true;
        }
    }
    handler(ctx, cur);
    return true;
}
bool nmb_command_buffer_signal_event(NmbCommandBuffer* cb, NmbEvent* ev, uint64_t val) {
    if (!cb || !ev) return false;
    std::lock_guard<std::mutex> g(cb->lock);
    cb->signalEvents.emplace_back(ev, val);
    return true;
}
bool nmb_command_buffer_wait_event(NmbCommandBuffer* cb, NmbEvent* ev, uint64_t val) {
    if (!cb || !ev) return false;
    std::lock_guard<std::mutex> g(cb->lock);
    cb->waitEvents.emplace_back(ev, val);
    return true;
}

NmbFence* nmb_fence_new(NmbDevice*) { return new NmbFence(); }
void nmb_fence_release(NmbFence* f) { delete f; }
bool nmb_encoder_update_fence(NmbEncoder*, NmbFence* f, uint64_t) {
    if (f) f->epoch++;
    return true;
}
bool nmb_encoder_wait_fence(NmbEncoder*, NmbFence*, uint64_t) { return true; }

// --- Encoders -----------------------------------------------------------------------------------

NmbEncoder* nmb_compute_encoder_new(NmbCommandBuffer* cb) {
    if (!cb) return nullptr;
    auto* e = new NmbEncoder();
    e->kind = NmbEncoder::kCompute;
    e->ncb = cb;
    return e;
}

NmbEncoder* nmb_blit_encoder_new(NmbCommandBuffer* cb) {
    if (!cb) return nullptr;
    auto* e = new NmbEncoder();
    e->kind = NmbEncoder::kBlit;
    e->ncb = cb;
    return e;
}

NmbEncoder* nmb_render_encoder_new(NmbCommandBuffer* cb, const struct NmbRenderPassDescriptor* desc) {
    if (!cb || !desc) return nullptr;
    auto* e = new NmbEncoder();
    e->kind = NmbEncoder::kRender;
    e->ncb = cb;
    for (int i = 0; i < 8; i++) e->rawColors[i] = desc->colors[i];
    e->rawDepth = desc->depth;
    e->rawStencil = desc->stencil;
    if (desc->colors[0].texture) {
        e->passW = uint32_t(desc->width ? desc->width : desc->colors[0].texture->tex->width());
        e->passH = uint32_t(desc->height ? desc->height : desc->colors[0].texture->tex->height());
    }
    if (desc->visibility && desc->visibility->buf) e->visibility = desc->visibility->buf;
    static std::atomic<int> rlog{0};
    if (rlog++ < 8) hmLog("hm-bridge: render_enc %ux%u c0=%p fmt=%llu load=%llu store=%llu",
                          e->passW, e->passH, desc->colors[0].texture,
                          desc->colors[0].texture ? (unsigned long long)desc->colors[0].texture->desc.format : 0ull,
                          (unsigned long long)desc->colors[0].load, (unsigned long long)desc->colors[0].store);
    return e;
}

bool nmb_render_color_unused(NmbEncoder* e, uint32_t index) {
    if (!e || e->kind != NmbEncoder::kRender) return false;
    // Matches frontend/0019 + 0024 + 0027 wins:
    //   1     -> c1 unused
    //   0x100 -> c0 load DontCare
    //   0x101 -> c1 load DontCare
    if (index == 1) {
        e->colorUnused[1] = true;
        return true;
    }
    if (index >= 0x100 && index < 0x108) {
        e->colorLoadDontCare[index - 0x100] = true;
        return true;
    }
    if (index < 8) {
        e->colorUnused[index] = true;
        return true;
    }
    return false;
}

bool nmb_encoder_end(NmbEncoder* e) {
    if (!e) return false;
    static std::atomic<int> en{0};
    int id = ++en;
    if (id <= 12) hmLog("hm-bridge: enc_end #%d kind=%d draws=%u", id, int(e->kind), e->drawCount);
    if (e->kind == NmbEncoder::kRender && e->drawCount == 0 && !e->discarded && e->rawColors[0].texture) {
        e->syncPassForDraw(true);
        if (e->pass.load == LoadAction::kClear) {
            if (id <= 16) hmLog("hm-trace: clear BEGIN #%d %ux%u ubwc=%d", id, e->passW, e->passH, int(e->rawColors[0].texture->ubwcTagged));
            bool ok = e->ncb->cb->clear(e->pass);
            if (!ok && id <= 12) hmLog("hm-bridge: clear fail: %s", e->ncb->cb->lastSkipped().c_str());
        }
    }
    e->ended = true;
    delete e;
    return true;
}

void nmb_encoder_discard(NmbEncoder* e) {
    static std::atomic<int> dc{0};
    if (dc++ < 8) hmLog("hm-bridge: enc_discard kind=%d", e ? int(e->kind) : -1);
    if (e) { e->discarded = true; delete e; }
}

bool nmb_encoder_set_buffer(NmbEncoder* e, uint32_t stage, NmbBuffer* b, uint64_t offset, uint32_t index) {
    if (!e || stage > 2 || index >= 32) return false;
    e->buffers[stage][index] = b ? EncSlotBuf{b->buf, b->origOffset, b->origOffset + offset} : EncSlotBuf{};
    e->maxBuf[stage] = std::max(e->maxBuf[stage], index + 1);
    return true;
}

bool nmb_encoder_set_buffer_offset(NmbEncoder* e, uint32_t stage, uint64_t offset, uint32_t index) {
    if (!e || stage > 2 || index >= 32 || !e->buffers[stage][index].buf) return false;
    e->buffers[stage][index].offset = e->buffers[stage][index].origOffset + offset;
    return true;
}

bool nmb_encoder_set_bytes(NmbEncoder* e, uint32_t stage, const void* bytes, size_t length, uint32_t index) {
    if (!e || stage > 2 || index >= 32) return false;
    uint64_t off = 0;
    auto slab = e->stageBytes(bytes, length, &off);
    if (!slab) return false;
    e->buffers[stage][index] = EncSlotBuf{slab, 0, off};
    e->maxBuf[stage] = std::max(e->maxBuf[stage], index + 1);
    return true;
}

bool nmb_encoder_set_texture(NmbEncoder* e, uint32_t stage, NmbTexture* t, uint32_t index) {
    if (!e || stage > 2 || index >= 32) return false;
    e->textures[stage][index] = t ? t->tex : nullptr;
    e->maxTex[stage] = std::max(e->maxTex[stage], index + 1);
    return true;
}

bool nmb_encoder_set_sampler(NmbEncoder* e, uint32_t stage, NmbSampler* s, uint32_t index) {
    if (!e || stage > 2 || index >= 32) return false;
    e->samplers[stage][index] = s ? s->sampler : nullptr;
    e->maxSamp[stage] = std::max(e->maxSamp[stage], index + 1);
    return true;
}

// --- Compute ------------------------------------------------------------------------------------

bool nmb_compute_set_pipeline(NmbEncoder* e, NmbComputePipeline* p) {
    if (!e || e->kind != NmbEncoder::kCompute || !p) return false;
    e->cpipe = p;
    return true;
}

bool nmb_compute_set_threadgroup_memory(NmbEncoder* e, uint32_t length, uint32_t index) {
    if (!e || index != 0) return false;
    e->tgBytes = length;
    return true;
}

bool nmb_compute_dispatch(NmbEncoder* e, const uint64_t size[3], const uint64_t per_group[3], bool threads) {
    if (!e || !e->cpipe || !e->cpipe->kernel || !size || !per_group) return false;
    const uint32_t l[3] = {
        uint32_t(std::max<uint64_t>(per_group[0], 1)),
        uint32_t(std::max<uint64_t>(per_group[1], 1)),
        uint32_t(std::max<uint64_t>(per_group[2], 1)),
    };
    const uint32_t g[3] = {
        uint32_t(threads ? (size[0] + l[0] - 1) / l[0] : std::max<uint64_t>(size[0], 1)),
        uint32_t(threads ? (size[1] + l[1] - 1) / l[1] : std::max<uint64_t>(size[1], 1)),
        uint32_t(threads ? (size[2] + l[2] - 1) / l[2] : std::max<uint64_t>(size[2], 1)),
    };
    Bindings b = e->buildBindings(0, &e->cpipe->inlineSamplers);
    b.sharedBytes = e->tgBytes;
    e->ncb->cb->keepAlive(e->cpipe->kernel);
    return e->ncb->cb->dispatch(e->cpipe->kernel->kernel, g, l, b);
}

// --- Render -------------------------------------------------------------------------------------

bool nmb_render_set_pipeline(NmbEncoder* e, NmbRenderPipeline* p) {
    if (!e || e->kind != NmbEncoder::kRender || !p) return false;
    e->rpipe = p;
    return true;
}

bool nmb_render_set_depth_stencil(NmbEncoder* e, NmbDepthStencil* ds) {
    if (!e || e->kind != NmbEncoder::kRender) return false;
    e->ds = ds;
    return true;
}

bool nmb_render_set_viewport(NmbEncoder* e, const double vp[6]) {
    if (!e || !vp) return false;
    e->vp = Viewport{vp[0], vp[1], vp[2], vp[3], vp[4], vp[5]};
    e->vpSet = true;
    return true;
}

bool nmb_render_set_scissor(NmbEncoder* e, const uint64_t r[4]) {
    if (!e || !r) return false;
    e->scissor = Scissor{uint32_t(r[0]), uint32_t(r[1]), uint32_t(r[2]), uint32_t(r[3])};
    return true;
}

bool nmb_render_set_raster(NmbEncoder* e, uint64_t cull_mode, uint64_t winding, uint64_t) {
    if (!e) return false;
    e->cullMode = uint32_t(cull_mode);
    e->winding = uint32_t(winding);
    return true;
}

bool nmb_render_set_stencil_reference(NmbEncoder* e, uint32_t front, uint32_t back) {
    if (!e) return false;
    e->stencilRefFront = front;
    e->stencilRefBack = back;
    return true;
}

bool nmb_render_set_blend_color(NmbEncoder* e, const float c[4]) {
    if (!e || !c) return false;
    for (int i = 0; i < 4; i++) e->blendColor[i] = c[i];
    return true;
}

bool nmb_render_set_depth_bias(NmbEncoder*, float, float, float) { return true; }
bool nmb_render_set_line_width(NmbEncoder*, float) { return true; }

bool nmb_render_set_visibility_mode(NmbEncoder* e, uint64_t mode, uint64_t offset) {
    if (!e) return false;
    e->visMode = uint32_t(mode);
    e->visOffset = offset;
    return true;
}

static bool recordDraw(NmbEncoder* e, uint64_t primitive, uint32_t start, uint32_t count,
                       uint32_t instances, uint32_t base_instance,
                       NmbBuffer* indices, uint64_t idxOff, uint64_t idxType, int32_t baseVertex) {
    if (!e || !e->rpipe || !e->rpipe->prog || !e->rawColors[0].texture || count == 0) return false;
    e->syncPassForDraw(e->drawCount == 0);
    Draw d{};
    d.primitive = Primitive(mapPrimitive(primitive));
    d.cullMode = e->cullMode;
    d.winding = e->winding;
    d.vertexStart = start;
    d.vertexCount = count;
    d.instanceCount = std::max<uint32_t>(instances, 1);
    d.baseInstance = base_instance;
    if (indices && indices->buf) {
        d.indexBuffer = indices->buf.get();
        d.indexOffset = indices->origOffset + idxOff;
        d.indexType = uint32_t(idxType);
        d.baseVertex = baseVertex;
    }
    d.viewport = e->vpSet ? e->vp : Viewport{0, 0, double(e->passW), double(e->passH), 0.0, 1.0};
    d.scissor = e->scissor;
    for (int i = 0; i < 4; i++) d.blendColor[i] = e->blendColor[i];
    if (e->ds) {
        d.depth = e->ds->depth;
        d.stencil = e->ds->stencil;
        d.stencil.frontReference = e->stencilRefFront;
        d.stencil.backReference = e->stencilRefBack;
    }
    if (e->visibility && e->visMode != 0) {
        d.visibility = e->visibility.get();
        d.visibilityMode = e->visMode;
        d.visibilityOffset = e->visOffset;
        d.visibilityReset = e->visFirst;
        e->visFirst = false;
    }
    Bindings vsb = e->buildBindings(1, &e->rpipe->vsInlineSamplers);
    Bindings fsb = e->buildBindings(2, &e->rpipe->fsInlineSamplers);
    e->ncb->cb->keepAlive(e->rpipe->prog);
    static std::atomic<int> dr_pre{0};
    if (dr_pre++ < 12) hmLog("hm-trace: draw BEGIN #%d (%s) %ux%u n=%u ubwc=%d", dr_pre.load(),
                             e->rpipe->prog->name.c_str(), e->passW, e->passH, count,
                             int(e->rawColors[0].texture->ubwcTagged));
    bool ok = e->ncb->cb->draw(e->rpipe->prog->program, e->pass, d, vsb, fsb);
    if (!ok) {
        static std::atomic<int> dlog{0};
        if (dlog++ < 20) hmLog("hm-bridge: draw refused (%s) %ux%u: %s",
                               e->rpipe->prog->name.c_str(), e->passW, e->passH, e->ncb->cb->lastSkipped().c_str());
    } else {
        static std::atomic<int> oklog{0};
        if (oklog++ < 8) hmLog("hm-bridge: draw ok (%s) %ux%u n=%u", e->rpipe->prog->name.c_str(), e->passW, e->passH, count);
    }
    e->drawCount++;
    return ok;
}

bool nmb_render_draw(NmbEncoder* e, uint64_t primitive, uint32_t start, uint32_t count, uint32_t instances, uint32_t base_instance) {
    return recordDraw(e, primitive, start, count, instances, base_instance, nullptr, 0, 0, 0);
}

bool nmb_render_draw_indexed(NmbEncoder* e, uint64_t primitive, uint32_t count, uint64_t index_type,
                             NmbBuffer* indices, uint64_t offset, uint32_t instances, int32_t base_vertex, uint32_t base_instance) {
    return recordDraw(e, primitive, 0, count, instances, base_instance, indices, offset, index_type, base_vertex);
}

// --- Blit ---------------------------------------------------------------------------------------

bool nmb_blit_copy_buffer(NmbEncoder* e, NmbBuffer* src, uint64_t soff, NmbBuffer* dst, uint64_t doff, uint64_t size) {
    if (!e || !src || !dst || !src->buf || !dst->buf) return false;
    return e->ncb->cb->copy(*src->buf, src->origOffset + soff, *dst->buf, dst->origOffset + doff, size);
}

bool nmb_blit_fill_buffer(NmbEncoder* e, NmbBuffer* b, uint64_t start, uint64_t end, uint8_t value) {
    if (!e || !b || !b->buf || end < start) return false;
    return e->ncb->cb->fill(*b->buf, b->origOffset + start, end - start, value);
}

bool nmb_blit_copy_texture(NmbEncoder* e, NmbTexture* src, uint64_t, uint64_t sl, const uint64_t so[3],
                           const uint64_t sz[3], NmbTexture* dst, uint64_t, uint64_t dl, const uint64_t do_[3]) {
    if (!e || !src || !dst || !src->tex || !dst->tex || !so || !sz || !do_) return false;
    render::BlitRect sr{uint32_t(so[0]), uint32_t(so[1]), uint32_t(sz[0]), uint32_t(sz[1])};
    render::BlitRect dr{uint32_t(do_[0]), uint32_t(do_[1]), uint32_t(sz[0]), uint32_t(sz[1])};
    return e->ncb->cb->blit(*src->tex, uint32_t(sl), sr, *dst->tex, uint32_t(dl), dr, false);
}

bool nmb_blit_buffer_to_texture(NmbEncoder* e, NmbBuffer* src, uint64_t offset, uint64_t bpr, uint64_t bpi,
                                const uint64_t sz[3], NmbTexture* dst, uint64_t slice, uint64_t level, const uint64_t o[3]) {
    if (!e || !src || !dst || !src->buf || !dst->tex || !sz || !o) return false;
    static std::atomic<int> b2t{0};
    if (b2t++ < 8) hmLog("hm-bridge: b2t fmt=%llu %llux%llu bpr=%llu", (unsigned long long)dst->desc.format,
                         (unsigned long long)sz[0], (unsigned long long)sz[1], (unsigned long long)bpr);
    const uint8_t* ptr = static_cast<const uint8_t*>(src->buf->contents()) + src->origOffset + offset;
    std::string why;
    bool ok = (sz[2] > 1 || slice > 0)
                  ? dst->tex->replaceSlices(uint32_t(level), uint32_t(o[0]), uint32_t(o[1]), uint32_t(slice + o[2]),
                                            uint32_t(sz[0]), uint32_t(sz[1]), uint32_t(sz[2]), ptr, bpr, bpi, &why)
                  : dst->tex->replace(uint32_t(level), uint32_t(o[0]), uint32_t(o[1]), uint32_t(sz[0]), uint32_t(sz[1]), ptr, bpr, &why);
    if (!ok) setErr(why);
    return ok;
}

bool nmb_blit_texture_to_buffer(NmbEncoder* e, NmbTexture* src, uint64_t slice, uint64_t level, const uint64_t o[3],
                                const uint64_t sz[3], NmbBuffer* dst, uint64_t offset, uint64_t bpr, uint64_t bpi) {
    if (!e || !src || !dst || !src->tex || !dst->buf || !sz || !o) return false;
    uint8_t* ptr = static_cast<uint8_t*>(dst->buf->contents()) + dst->origOffset + offset;
    std::string why;
    bool ok = (sz[2] > 1 || slice > 0)
                  ? src->tex->readSlices(uint32_t(level), uint32_t(o[0]), uint32_t(o[1]), uint32_t(slice + o[2]),
                                         uint32_t(sz[0]), uint32_t(sz[1]), uint32_t(sz[2]), ptr, bpr, bpi, &why)
                  : src->tex->read(uint32_t(level), uint32_t(o[0]), uint32_t(o[1]), uint32_t(sz[0]), uint32_t(sz[1]), ptr, bpr, &why);
    if (!ok) setErr(why);
    return ok;
}

bool nmb_blit_generate_mipmaps(NmbEncoder* e, NmbTexture* t) {
    if (!e || !t || !t->tex) return false;
    bool ok = e->ncb->cb->generateMipmaps(*t->tex);
    static std::atomic<int> gm{0};
    if (!ok || gm++ < 5) hmLog("hm-bridge: gen_mips ok=%d fmt=%llu %ux%u: %s", int(ok), (unsigned long long)t->desc.format,
                               t->tex->width(), t->tex->height(), ok ? "" : e->ncb->cb->lastSkipped().c_str());
    return ok;
}

// Compatibility stubs for frontend telemetry symbols normally exported by libnative_metal_bridge.a
uint64_t m2v_negroni_host_invalidate_stat(uint32_t) { return 0; }
void spes_draw_prof_take(uint64_t out[9]) {
    if (out) memset(out, 0, 9 * sizeof(uint64_t));
}

}  // extern "C"
