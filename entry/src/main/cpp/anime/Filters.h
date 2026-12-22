#pragma once
#include <GLES3/gl3.h>
#include <GLES2/gl2ext.h>

namespace anime {
// All resources belong to the renderer's private EGL context.
class Filters {
public:
    bool init();
    bool resize(int width, int height);
    bool draw(const float *matrix, bool restore);
    GLuint external = 0;
private:
    bool pass(GLuint program, GLuint source, GLuint base, GLuint target);
    int w = 0, h = 0;
    GLuint convert = 0, framebuffer = 0;
    GLuint upscale[5] = {}, restore[4] = {};
    GLuint original = 0, repaired = 0, ping[2] = {};
};
}
