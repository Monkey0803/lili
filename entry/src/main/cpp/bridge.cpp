#include <multimedia/player_framework/native_avcapability.h>
#include <napi/native_api.h>
#include <cstdint>
#include <sys/statvfs.h>
#include <unistd.h>
#include <cstdlib>
#include <string>

extern "C" char* lili_parse(const uint8_t*, size_t, bool);
extern "C" void lili_free(char*);
extern "C" double lili_clock(double, bool, double);

template<bool Dash>
static napi_value Parse(napi_env env, napi_callback_info info) {
    napi_value arg, result;
    size_t count = 1, len = 0;
    void* data = nullptr;
    if (napi_get_cb_info(env, info, &count, &arg, nullptr, nullptr) != napi_ok || count != 1 ||
        napi_get_arraybuffer_info(env, arg, &data, &len) != napi_ok || !data || len > 8388608) {
        napi_throw_type_error(env, nullptr, "Expected a media buffer up to 8 MiB");
        return nullptr;
    }
    auto text = lili_parse(static_cast<const uint8_t*>(data), len, Dash);
    if (!text) {
        napi_throw_error(env, nullptr, "Invalid media response");
        return nullptr;
    }
    auto status = napi_create_string_utf8(env, text, NAPI_AUTO_LENGTH, &result);
    lili_free(text);
    return status == napi_ok ? result : nullptr;
}

static napi_value Clock(napi_env env, napi_callback_info info) {
    napi_value args[3], result;
    size_t count = 3;
    double position, rate;
    bool playing;
    if (napi_get_cb_info(env, info, &count, args, nullptr, nullptr) != napi_ok || count != 3 ||
        napi_get_value_double(env, args[0], &position) != napi_ok ||
        napi_get_value_bool(env, args[1], &playing) != napi_ok ||
        napi_get_value_double(env, args[2], &rate) != napi_ok || !(rate > 0 && rate <= 4)) {
        napi_throw_type_error(env, nullptr, "Expected position, playback state and speed");
        return nullptr;
    }
    napi_create_double(env, lili_clock(position, playing, rate), &result);
    return result;
}

static napi_value SupportsVideo(napi_env env, napi_callback_info info) {
    napi_value args[3], result;
    size_t count = 3;
    int32_t codec, width, height;
    bool supported = false;
    if (napi_get_cb_info(env, info, &count, args, nullptr, nullptr) == napi_ok && count == 3 &&
        napi_get_value_int32(env, args[0], &codec) == napi_ok && codec >= 1 && codec <= 3 &&
        napi_get_value_int32(env, args[1], &width) == napi_ok && width > 0 &&
        napi_get_value_int32(env, args[2], &height) == napi_ok && height > 0) {
        const char* mime = codec == 1 ? OH_AVCODEC_MIMETYPE_VIDEO_AVC :
                           codec == 2 ? OH_AVCODEC_MIMETYPE_VIDEO_HEVC : OH_AVCODEC_MIMETYPE_VIDEO_AV1;
        auto capability = OH_AVCodec_GetCapability(mime, false);
        supported = capability && OH_AVCapability_IsVideoSizeSupported(capability, width, height);
    }
    napi_get_boolean(env, supported, &result);
    return result;
}

extern "C" uint32_t lili_close(uint16_t);
extern "C" char* lili_stats(uint16_t);
extern "C" void lili_window(uint16_t, uint32_t, uint32_t, uint32_t, uint32_t);
static napi_value SetWindow(napi_env env, napi_callback_info info) {
    napi_value args[5], result;
    uint32_t values[5]{};
    size_t count = 5;
    if (napi_get_cb_info(env, info, &count, args, nullptr, nullptr) != napi_ok || count != 5) return nullptr;
    for (size_t i = 0; i < count; ++i) {
        if (napi_get_value_uint32(env, args[i], values + i) != napi_ok) return nullptr;
    }
    if (values[0] <= UINT16_MAX) lili_window(values[0], values[1], values[2], values[3], values[4]);
    napi_get_undefined(env, &result);
    return result;
}

static napi_value ManifestStats(napi_env env, napi_callback_info info) {
    napi_value arg, result;
    size_t count = 1;
    uint32_t port = 0;
    if (napi_get_cb_info(env, info, &count, &arg, nullptr, nullptr) != napi_ok || count != 1 ||
        napi_get_value_uint32(env, arg, &port) != napi_ok || port > UINT16_MAX) return nullptr;
    auto text = lili_stats(static_cast<uint16_t>(port));
    auto status = napi_create_string_utf8(env, text ? text : "{}", NAPI_AUTO_LENGTH, &result);
    if (text) lili_free(text);
    return status == napi_ok ? result : nullptr;
}

static napi_value CloseManifest(napi_env env, napi_callback_info info) {
    napi_value arg, result;
    size_t count = 1;
    uint32_t port = 0, served = 0;
    if (napi_get_cb_info(env, info, &count, &arg, nullptr, nullptr) == napi_ok && count == 1 &&
        napi_get_value_uint32(env, arg, &port) == napi_ok && port <= UINT16_MAX) {
        served = lili_close(static_cast<uint16_t>(port));
    }
    napi_create_uint32(env, served, &result);
    return result;
}

napi_value StartAnime(napi_env, napi_callback_info);
napi_value SetAnime(napi_env, napi_callback_info);
static napi_value Init(napi_env env, napi_value exports) {
    napi_property_descriptor methods[] = {
        {"startAnime", nullptr, StartAnime, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"setAnime", nullptr, SetAnime, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"supportsVideo", nullptr, SupportsVideo, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"decode", nullptr, Parse<false>, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"setWindow", nullptr, SetWindow, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"manifestStats", nullptr, ManifestStats, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"closeManifest", nullptr, CloseManifest, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"manifest", nullptr, Parse<true>, nullptr, nullptr, nullptr, napi_default, nullptr},
        {"clock", nullptr, Clock, nullptr, nullptr, nullptr, napi_default, nullptr}
    };
    napi_define_properties(env, exports, sizeof(methods) / sizeof(methods[0]), methods);
    return exports;
}
static napi_module module = {1, 0, nullptr, Init, "lili", nullptr, {nullptr}};
extern "C" __attribute__((constructor)) void RegisterLili() { napi_module_register(&module); }

// Never publish media files. An unlinked fd is reclaimed even on process death.
extern "C" int32_t lili_temporary(const char* dir, uint64_t cap) {
    struct statvfs space{};
    if (!dir || statvfs(dir, &space) || !space.f_frsize ||
        space.f_bavail < (cap * 2) / space.f_frsize + 1) return -1;
    std::string name = std::string(dir) + "/lili-XXXXXX";
    int fd = mkstemp(&name[0]);
    if (fd >= 0 && unlink(name.c_str())) {
        close(fd);
        return -1;
    }
    return fd;
}
