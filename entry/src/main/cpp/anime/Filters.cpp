#include "Filters.h"
#include "Restore.h"
#include "Upscale.h"
#include <string>
#include <deviceinfo.h>
#include <cstring>
#include <hilog/log.h>

namespace anime {
namespace {
constexpr auto vertex = R"glsl(#version 300 es
out highp vec2 uv;
void main() {
    uv = vec2((gl_VertexID << 1) & 2, gl_VertexID & 2);
    gl_Position = vec4(uv * 2.0 - 1.0, 0.0, 1.0);
}
)glsl";
constexpr auto convertSource = R"glsl(#version 300 es
#extension GL_OES_EGL_image_external_essl3 : require
precision highp float;
uniform samplerExternalOES video;
uniform mat4 transform;
uniform bool flipEmulatorY;
in vec2 uv;
out vec4 color;
void main() {
    vec2 sourceUV = flipEmulatorY ? vec2(uv.x, 1.0 - uv.y) : uv;
    color = texture(video, (transform * vec4(sourceUV, 0.0, 1.0)).xy);
}
)glsl";
constexpr auto prefix = R"glsl(#version 300 es
precision highp float;
uniform highp sampler2D src;
uniform highp sampler2D base;
in vec2 uv;
out vec4 color;
#define stepUV (1.0 / vec2(textureSize(src, 0)))
#define sampleOffset(offset) texture(src, uv + (offset) * stepUV)
)glsl";
constexpr auto intermediate = "void main() { color = hook(); }";
constexpr auto finalPass = "void main() { color = vec4(hook().rgb, 1.0); }";

GLuint compile(GLenum type, const char *source) {
    GLuint shader = glCreateShader(type);
    glShaderSource(shader, 1, &source, nullptr);
    glCompileShader(shader);
    GLint ok = 0;
    glGetShaderiv(shader, GL_COMPILE_STATUS, &ok);
    if (!ok) {
        char log[512] = {};
        glGetShaderInfoLog(shader, sizeof(log), nullptr, log);
        OH_LOG_Print(LOG_APP, LOG_ERROR, 0, "Anime4K", "Shader: %{public}s", log);
        glDeleteShader(shader);
        return 0;
    }
    return shader;
}

GLuint link(GLuint vs, const std::string &source) {
    GLuint fs = compile(GL_FRAGMENT_SHADER, source.c_str());
    if (!fs) return 0;
    GLuint program = glCreateProgram();
    glAttachShader(program, vs);
    glAttachShader(program, fs);
    glDeleteShader(fs);
    glLinkProgram(program);
    GLint ok = 0;
    glGetProgramiv(program, GL_LINK_STATUS, &ok);
    if (!ok) return 0;
    glUseProgram(program);
    glUniform1i(glGetUniformLocation(program, "base"), 1);
    glUniform1i(glGetUniformLocation(program, "src"), 2);
    return program;
}

void setup(GLenum target, GLuint texture, GLint filter) {
    glBindTexture(target, texture);
    glTexParameteri(target, GL_TEXTURE_MIN_FILTER, filter);
    glTexParameteri(target, GL_TEXTURE_MAG_FILTER, filter);
    glTexParameteri(target, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
    glTexParameteri(target, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
}
}

bool Filters::init() {
    GLuint vs = compile(GL_VERTEX_SHADER, vertex);
    if (!vs || !(convert = link(vs, convertSource))) return false;
    for (int i = 0; i < 5; ++i) {
        upscale[i] = link(vs, std::string(prefix) + Upscale[i] + (i == 4 ? finalPass : intermediate));
        if (!upscale[i]) return false;
        if (i < 4) {
            restore[i] = link(vs, std::string(prefix) + Restore[i] + (i == 3 ? finalPass : intermediate));
            if (!restore[i]) return false;
        }
    }
    glDeleteShader(vs);
    glGenFramebuffers(1, &framebuffer);
    glActiveTexture(GL_TEXTURE0);
    glUseProgram(convert);
    glUniform1i(glGetUniformLocation(convert, "video"), 0);
    // NativeImage's transform already handles the vertical origin on hardware.
    // The HarmonyOS emulator's DGLES external texture uses the opposite origin.
    const char *model = OH_GetProductModel();
    glUniform1i(glGetUniformLocation(convert, "flipEmulatorY"), model && std::strcmp(model, "emulator") == 0);
    glGenTextures(1, &external);
    setup(GL_TEXTURE_EXTERNAL_OES, external, GL_LINEAR);
    glGenTextures(1, &original);
    glGenTextures(1, &repaired);
    glGenTextures(2, ping);
    return glGetError() == GL_NO_ERROR;
}

bool Filters::resize(int width, int height) {
    GLint limit = 0;
    glGetIntegerv(GL_MAX_TEXTURE_SIZE, &limit);
    if (width <= 0 || height <= 0 || width > limit / 2 || height > limit / 2) return false;
    w = width;
    h = height;
    // Keep the decoder's external texture isolated on unit 0, including during allocation.
    glActiveTexture(GL_TEXTURE2);
    for (GLuint t : {original, repaired, ping[0], ping[1]}) {
        // CNN activations are signed. Normalized RGBA8 would clip negative features.
        bool feature = t == ping[0] || t == ping[1];
        setup(GL_TEXTURE_2D, t, feature ? GL_NEAREST : GL_LINEAR);
        glTexImage2D(GL_TEXTURE_2D, 0, feature ? GL_RGBA16F : GL_RGBA8, w, h, 0,
                     GL_RGBA, feature ? GL_HALF_FLOAT : GL_UNSIGNED_BYTE, nullptr);
    }
    return glGetError() == GL_NO_ERROR;
}

bool Filters::pass(GLuint program, GLuint source, GLuint base, GLuint target) {
    glBindFramebuffer(GL_FRAMEBUFFER, target ? framebuffer : 0);
    if (target) {
        glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, target, 0);
        if (glCheckFramebufferStatus(GL_FRAMEBUFFER) != GL_FRAMEBUFFER_COMPLETE) return false;
    }
    glViewport(0, 0, target ? w : 2*w, target ? h : 2*h);
    glUseProgram(program);
    glActiveTexture(GL_TEXTURE1);
    glBindTexture(GL_TEXTURE_2D, base);
    glActiveTexture(GL_TEXTURE2);
    glBindTexture(GL_TEXTURE_2D, source);
    glDisable(GL_BLEND);
    glClearColor(0, 0, 0, 0);
    glClear(GL_COLOR_BUFFER_BIT);
    glDrawArrays(GL_TRIANGLES, 0, 3);
    return glGetError() == GL_NO_ERROR;
}

bool Filters::draw(const float *matrix, bool repair) {
    glUseProgram(convert);
    glActiveTexture(GL_TEXTURE0);
    glBindTexture(GL_TEXTURE_EXTERNAL_OES, external);
    glUniformMatrix4fv(glGetUniformLocation(convert, "transform"), 1, GL_FALSE, matrix);
    if (!pass(convert, 0, 0, original)) return false;
    GLuint base = original;
    if (repair) {
        for (int i = 0; i < 4; ++i) {
            if (!pass(restore[i], i ? ping[(i-1)%2] : original, original, i == 3 ? repaired : ping[i%2])) return false;
        }
        base = repaired;
    }
    for (int i = 0; i < 4; ++i) {
        if (!pass(upscale[i], i ? ping[(i-1)%2] : base, base, ping[i%2])) return false;
    }
    return pass(upscale[4], ping[1], base, 0);
}
}
