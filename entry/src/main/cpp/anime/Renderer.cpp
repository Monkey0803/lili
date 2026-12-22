#include "Filters.h"
#include <native_image/graphic_error_code.h>
#include <hilog/log.h>
#include <EGL/egl.h>
#include <native_image/native_image.h>
#include <native_window/external_window.h>
#include <napi/native_api.h>
#include <condition_variable>
#include <cstdlib>
#include <memory>
#include <mutex>
#include <string>
#include <thread>
#include <unordered_map>

namespace {
struct Config {
    int width = 0, height = 0, mode = 0, ratio = 0;
};

// Frame callbacks use an opaque integer, never a raw pointer to a released renderer.
struct Control {
    std::mutex lock;
    std::condition_variable wake;
    Config config;
    bool frame = false, redraw = false, stop = false;
    napi_threadsafe_function events = nullptr;
    std::thread worker;

    void shutdown() {
        std::lock_guard<std::mutex> guard(lock);
        stop = true;
        wake.notify_one();
    }

    void send(const std::string &event) {
        auto data = std::make_unique<std::string>(event);
        if (napi_call_threadsafe_function(events, data.get(), napi_tsfn_nonblocking) == napi_ok) data.release();
    }
};
std::mutex registryLock;
std::unordered_map<uint32_t, std::shared_ptr<Control>> registry;
uint32_t serial = 0;

void frameAvailable(void *opaque) {
    std::lock_guard<std::mutex> guard(registryLock);
    auto it = registry.find(static_cast<uint32_t>(reinterpret_cast<uintptr_t>(opaque)));
    if (it == registry.end()) return;
    Control &c = *it->second;
    std::lock_guard<std::mutex> lock(c.lock);
    c.frame = true;
    c.wake.notify_one();
}

class Renderer {
    EGLDisplay display = EGL_NO_DISPLAY;
    EGLContext context = EGL_NO_CONTEXT;
    EGLSurface scratch = EGL_NO_SURFACE, output = EGL_NO_SURFACE;
    EGLConfig format = nullptr;
    OHNativeWindow *window = nullptr;
    OH_NativeImage *input = nullptr;
    anime::Filters filters;
    Config last;
    float matrix[16] = {};

    bool resize(const Config &cfg) {
        if (!filters.resize(cfg.width, cfg.height)) return false;
        if (output) {
            if (!eglMakeCurrent(display, scratch, scratch, context)) return false;
            eglDestroySurface(display, output);
            output = EGL_NO_SURFACE;
        }
        if (OH_NativeWindow_NativeWindowHandleOpt(window, SET_BUFFER_GEOMETRY,
                                                   cfg.width * 2, cfg.height * 2) != 0) return false;
        output = eglCreateWindowSurface(display, format, reinterpret_cast<EGLNativeWindowType>(window), nullptr);
        if (!output || !eglMakeCurrent(display, output, output, context)) return false;
        EGLint w = 0, h = 0;
        eglQuerySurface(display, output, EGL_WIDTH, &w);
        eglQuerySurface(display, output, EGL_HEIGHT, &h);
        return w == cfg.width * 2 && h == cfg.height * 2;
    }

public:
    ~Renderer() {
        if (input) {
            OH_NativeImage_UnsetOnFrameAvailableListener(input);
            OH_NativeImage_Destroy(&input);
        }
        if (display) {
            eglMakeCurrent(display, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
            if (output) eglDestroySurface(display, output);
            if (scratch) eglDestroySurface(display, scratch);
            if (context) eglDestroyContext(display, context);
            eglReleaseThread();
        }
        if (window) OH_NativeWindow_DestroyNativeWindow(window);
    }

    uint64_t init(uint64_t surface, uint32_t id) {
        display = eglGetDisplay(EGL_DEFAULT_DISPLAY);
        if (!display || !eglInitialize(display, nullptr, nullptr)) return 0;
        const EGLint attrs[] = {EGL_SURFACE_TYPE, EGL_WINDOW_BIT | EGL_PBUFFER_BIT,
            EGL_RENDERABLE_TYPE, EGL_OPENGL_ES3_BIT, EGL_RED_SIZE, 8, EGL_GREEN_SIZE, 8,
            EGL_BLUE_SIZE, 8, EGL_ALPHA_SIZE, 8, EGL_NONE};
        const EGLint version[] = {EGL_CONTEXT_CLIENT_VERSION, 3, EGL_NONE};
        const EGLint size[] = {EGL_WIDTH, 1, EGL_HEIGHT, 1, EGL_NONE};
        EGLint count = 0;
        if (!eglChooseConfig(display, attrs, &format, 1, &count) || !count) return 0;
        context = eglCreateContext(display, format, EGL_NO_CONTEXT, version);
        scratch = eglCreatePbufferSurface(display, format, size);
        if (!context || !scratch || !eglMakeCurrent(display, scratch, scratch, context)) return 0;
        if (!filters.init() || OH_NativeWindow_CreateNativeWindowFromSurfaceId(surface, &window)) return 0;
        input = OH_NativeImage_Create(filters.external, GL_TEXTURE_EXTERNAL_OES);
        uint64_t src = 0;
        if (!input || OH_NativeImage_GetSurfaceId(input, &src)) return 0;
        OH_NativeImage_SetDropBufferMode(input, true);
        OH_OnFrameAvailableListener listener{reinterpret_cast<void *>(static_cast<uintptr_t>(id)), frameAvailable};
        return OH_NativeImage_SetOnFrameAvailableListener(input, listener) == 0 ? src : 0;
    }

    bool render(Control &control) {
        for (;;) {
            std::unique_lock<std::mutex> lock(control.lock);
            control.wake.wait(lock, [&] {
                return control.stop || (control.config.width > 0 && (control.frame || (last.mode && control.redraw)));
            });
            if (control.stop) return true;
            Config cfg = control.config;
            bool update = control.frame;
            control.frame = control.redraw = false;
            lock.unlock();
            glActiveTexture(GL_TEXTURE0);
            if (update) {
                auto code = OH_NativeImage_UpdateSurfaceImage(input);
                if (code == NATIVE_ERROR_NO_BUFFER) continue;
                if (code || OH_NativeImage_GetTransformMatrixV2(input, matrix)) {
                    OH_LOG_Print(LOG_APP, LOG_WARN, 0, "Anime4K", "Frame import failed: %{public}d", code);
                    return false;
                }
            }
            bool resized = last.width != cfg.width || last.height != cfg.height;
            if (resized && !resize(cfg)) return false;
            if (resized || last.ratio != cfg.ratio) {
                auto scale = cfg.ratio == 0 ? OH_SCALING_MODE_SCALE_FIT_V2 :
                    cfg.ratio == 1 ? OH_SCALING_MODE_SCALE_CROP_V2 : OH_SCALING_MODE_SCALE_TO_WINDOW_V2;
                if (OH_NativeWindow_NativeWindowSetScalingModeV2(window, scale)) return false;
            }
            if (!filters.draw(matrix, cfg.mode == 2) || !eglSwapBuffers(display, output)) return false;
            if (cfg.mode != last.mode) {
                OH_LOG_Print(LOG_APP, LOG_INFO, 0, "Anime4K", "Mode %{public}d output %{public}dx%{public}d",
                             cfg.mode, cfg.width * 2, cfg.height * 2);
                control.send(cfg.mode == 2 ? "quality" : "fast");
            }
            last = cfg;
        }
    }
};

void run(uint32_t id, uint64_t target, std::shared_ptr<Control> control) {
    bool ok = false;
    {
        Renderer renderer;
        auto src = renderer.init(target, id);
        if (src) {
            control->send(std::to_string(src));
            ok = renderer.render(*control);
        }
    }
    {
        std::lock_guard<std::mutex> guard(registryLock);
        registry.erase(id);
    }
    control->send(ok ? "closed" : "failed");
    napi_release_threadsafe_function(control->events, napi_tsfn_release);
}

// Retain the worker until its final JS event has drained. Environment teardown
// can happen without ArkUI delivering a page disappearance callback.
void shutdownWorker(void *opaque) {
    auto &control = *static_cast<std::shared_ptr<Control> *>(opaque);
    control->shutdown();
}

void finalizeWorker(napi_env env, void *opaque, void *) {
    std::unique_ptr<std::shared_ptr<Control>> owner(static_cast<std::shared_ptr<Control> *>(opaque));
    if (env) napi_remove_env_cleanup_hook(env, shutdownWorker, opaque);
    auto &control = **owner;
    control.shutdown();
    if (control.worker.joinable()) control.worker.join();
}

void deliver(napi_env env, napi_value cb, void *, void *opaque) {
    std::unique_ptr<std::string> event(static_cast<std::string *>(opaque));
    if (!env || !cb) return;
    napi_value value, receiver;
    napi_get_undefined(env, &receiver);
    napi_create_string_utf8(env, event->c_str(), event->size(), &value);
    napi_call_function(env, receiver, cb, 1, &value, nullptr);
}
}

napi_value StartAnime(napi_env env, napi_callback_info info) {
    napi_value args[2], result, name;
    size_t n = 2, length = 0;
    char text[32] = {};
    napi_create_uint32(env, 0, &result);
    if (napi_get_cb_info(env, info, &n, args, nullptr, nullptr) != napi_ok || n != 2 ||
        napi_get_value_string_utf8(env, args[0], text, sizeof(text), &length) != napi_ok) return result;
    uint64_t surface = strtoull(text, nullptr, 10);
    if (!surface) return result;
    auto control = std::make_shared<Control>();
    napi_create_string_utf8(env, "Anime4K", NAPI_AUTO_LENGTH, &name);
    auto owner = std::make_unique<std::shared_ptr<Control>>(control);
    if (napi_create_threadsafe_function(env, args[1], nullptr, name, 0, 1, owner.get(), finalizeWorker,
                                        nullptr, deliver, &control->events) != napi_ok) return result;
    napi_add_env_cleanup_hook(env, shutdownWorker, owner.release());
    std::lock_guard<std::mutex> guard(registryLock);
    uint32_t id = ++serial;
    registry[id] = control;
    try {
        control->worker = std::thread(run, id, surface, control);
    } catch (const std::system_error &) {
        registry.erase(id);
        napi_release_threadsafe_function(control->events, napi_tsfn_release);
        return result;
    }
    napi_create_uint32(env, id, &result);
    return result;
}

napi_value SetAnime(napi_env env, napi_callback_info info) {
    napi_value args[5], result;
    int32_t v[5] = {};
    size_t count = 5;
    napi_get_undefined(env, &result);
    if (napi_get_cb_info(env, info, &count, args, nullptr, nullptr) != napi_ok || count != 5) return result;
    for (size_t i = 0; i < count; ++i)
        if (napi_get_value_int32(env, args[i], &v[i]) != napi_ok) return result;
    std::lock_guard<std::mutex> guard(registryLock);
    auto it = registry.find(v[0]);
    if (it == registry.end()) return result;
    auto &c = *it->second;
    std::lock_guard<std::mutex> lock(c.lock);
    if (!v[3]) c.stop = true;
    else {
        c.config = {v[1], v[2], v[3], v[4]};
        c.redraw = true;
    }
    c.wake.notify_one();
    return result;
}
