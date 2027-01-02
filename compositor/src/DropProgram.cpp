#include "DropProgram.hpp"

#include <algorithm>
#include <cmath>
#include <vector>

namespace gf::drop {

    namespace {
        // Positions are shares of the shape's bounds; the fragment shader works in layout pixels from their corner.
        constexpr const char* kVertex = R"(#version 300 es
uniform mat3 projection;
uniform vec2 size;
layout(location = 0) in vec2 at;
out vec2 v;
void main() {
    gl_Position = vec4(projection * vec3(at, 1.0), 1.0);
    v = at * size;
}
)";

        constexpr const char* kFragment = R"(#version 300 es
precision highp float;
in vec2 v;
uniform vec4 window;      // its middle and half its size
uniform vec4 form;        // radius, margin of Mist, opacity of the picture, of what it draws outside its outline
uniform vec4 tile;
uniform float tileRadius;
uniform vec4 neckEnds[2];
uniform vec3 neckRadii[2]; // at each end, and how much thinner in the middle
uniform int necks;
uniform sampler2D picture;
uniform vec4 pictureUv;   // scale, offset
uniform sampler2D backdrop;
uniform vec4 backdropUv;
uniform vec3 tint;
uniform vec4 edge;
uniform vec4 grain;
uniform vec4 look;        // density, saturation, shadow, its reach
uniform vec3 mist;        // opacity, how far two parts melt, has a backdrop
uniform float aa;
layout(location = 0) out vec4 color;

float box(vec2 p, vec2 c, vec2 b, float r) {
    vec2 q = abs(p - c) - b + r;
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
float neck(vec2 p, vec4 ends, vec3 r) {
    vec2 a = p - ends.xy, along = ends.zw - ends.xy;
    float h = clamp(dot(a, along) / max(dot(along, along), 0.01), 0.0, 1.0);
    return length(a - along * h) - max(0.0, mix(r.x, r.y, h) - r.z * 4.0 * h * (1.0 - h));
}
float melt(float a, float b, float k) {
    float h = max(k - abs(a - b), 0.0) / k;
    return min(a, b) - h * h * k * 0.25;
}
float noise(vec2 p) {
    return fract(sin(dot(floor(p), vec2(12.9898, 78.233))) * 43758.5453) - 0.5;
}
void main() {
    float frame = box(v, window.xy, window.zw, form.x);
    vec4 shown = vec4(0.0);
    if (form.z > 0.0) {
        vec2 uv = v * pictureUv.xy + pictureUv.zw;
        if (all(greaterThanEqual(uv, vec2(0.0))) && all(lessThanEqual(uv, vec2(1.0))))
            shown = texture(picture, uv) * form.z * mix(smoothstep(aa, -aa, frame), 1.0, form.w);
    }
    if (mist.x <= 0.0 || shown.a > 0.996) { // the window alone, or nothing to see through it
        color = shown;
        return;
    }
    float d = box(v, window.xy, window.zw + form.y, form.x + form.y);
    if (tile.z > 0.0)
        d = melt(d, box(v, tile.xy, tile.zw, tileRadius), mist.y);
    // The two ends of a neck that has let go do not melt into each other: a bead would show between them at once.
    float n = neck(v, neckEnds[0], neckRadii[0]);
    if (necks > 1)
        n = min(n, neck(v, neckEnds[1], neckRadii[1]));
    if (necks > 0)
        d = melt(d, n, mist.y);
    float inside = smoothstep(aa, -aa, d);
    vec3 c = tint;
    if (inside > 0.0) {
        if (mist.z > 0.0) {
            vec3 behind = texture(backdrop, v * backdropUv.xy + backdropUv.zw).rgb;
            behind = mix(vec3(dot(behind, vec3(0.2126, 0.7152, 0.0722))), behind, look.y);
            c = mix(behind, tint, look.x);
        }
        c = mix(c, edge.rgb, edge.a * smoothstep(1.0, 0.5, abs(d + 0.5)));
        c = mix(c, grain.rgb, clamp(grain.a + grain.a * 2.0 * noise(v / aa), 0.0, 1.0));
    }
    float shade = look.z * exp(-max(d, 0.0) * 4.0 / look.w) * smoothstep(look.w, 0.0, d) * (1.0 - inside);
    vec4 under = vec4(clamp(c, 0.0, 1.0) * inside, inside + shade) * mist.x;
    color = shown + under * (1.0 - shown.a);
}
)";

        // Two passes of a wide, soft filter over an already small copy.
        constexpr const char* kSoftenFragment = R"(#version 300 es
precision highp float;
in vec2 v;
uniform sampler2D source;
uniform vec4 uv;
uniform vec2 stride;
layout(location = 0) out vec4 color;
void main() {
    vec2 at = v * uv.xy + uv.zw;
    vec3 sum = vec3(0.0);
    float all = 0.0;
    for (int i = -6; i <= 6; ++i) {
        float w = exp(-float(i * i) / 14.0);
        sum += texture(source, clamp(at + stride * float(i), vec2(0.0), vec2(1.0))).rgb * w;
        all += w;
    }
    color = vec4(sum / all, 1.0);
}
)";

        GLuint compile(GLenum kind, const char* source, std::string& why) {
            const GLuint shader = glCreateShader(kind);
            if (shader == 0) {
                why = "no shader";
                return 0;
            }
            glShaderSource(shader, 1, &source, nullptr);
            glCompileShader(shader);
            GLint ok = GL_FALSE;
            glGetShaderiv(shader, GL_COMPILE_STATUS, &ok);
            if (ok == GL_TRUE)
                return shader;
            std::array<char, 512> info{};
            glGetShaderInfoLog(shader, static_cast<GLsizei>(info.size()), nullptr, info.data());
            why = info.data();
            glDeleteShader(shader);
            return 0;
        }

        GLuint link(const char* fragment, std::string& why) {
            const GLuint vs = compile(GL_VERTEX_SHADER, kVertex, why);
            const GLuint fs = vs != 0 ? compile(GL_FRAGMENT_SHADER, fragment, why) : 0;
            GLuint       program = 0;
            if (vs != 0 && fs != 0) {
                program = glCreateProgram();
                glAttachShader(program, vs);
                glAttachShader(program, fs);
                glLinkProgram(program);
                GLint ok = GL_FALSE;
                glGetProgramiv(program, GL_LINK_STATUS, &ok);
                if (ok != GL_TRUE) {
                    std::array<char, 512> info{};
                    glGetProgramInfoLog(program, static_cast<GLsizei>(info.size()), nullptr, info.data());
                    why = info.data();
                    glDeleteProgram(program);
                    program = 0;
                }
            }
            if (vs != 0)
                glDeleteShader(vs);
            if (fs != 0)
                glDeleteShader(fs);
            return program;
        }

        float f(double v) {
            return static_cast<float>(v);
        }

        // Scale and offset that take a point of `from`, counted from `from`'s corner, to its place in `p` (0 to 1).
        std::array<float, 4> uvOf(const Box& from, const Picture& p) {
            const double kx = 1 / std::max(p.box.w, 1e-6), ky = 1 / std::max(p.box.h, 1e-6);
            const double ox = (from.x - p.box.x) * kx, oy = (from.y - p.box.y) * ky;
            if (p.flipped)
                return {f(kx), f(-ky), f(ox), f(1 - oy)};
            return {f(kx), f(ky), f(ox), f(oy)};
        }

        void bindTexture(GLenum unit, GLuint texture) {
            glActiveTexture(unit);
            glBindTexture(GL_TEXTURE_2D, texture);
            glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR);
            glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR);
            glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE);
            glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE);
        }

    } // namespace

    bool Program::make(std::string& why) {
        if (ready())
            return true;
        m_program = link(kFragment, why);
        m_soften  = m_program != 0 ? link(kSoftenFragment, why) : 0;
        if (m_program == 0 || m_soften == 0) {
            drop();
            return false;
        }
        constexpr std::array<float, 8> kCorners{0, 0, 1, 0, 0, 1, 1, 1}; // the unit square, two triangles
        glGenVertexArrays(1, &m_array);
        glGenBuffers(1, &m_vertices);
        glBindVertexArray(m_array);
        glBindBuffer(GL_ARRAY_BUFFER, m_vertices);
        glBufferData(GL_ARRAY_BUFFER, sizeof(kCorners), kCorners.data(), GL_STATIC_DRAW);
        glEnableVertexAttribArray(0);
        glVertexAttribPointer(0, 2, GL_FLOAT, GL_FALSE, 0, nullptr);
        const auto at = [this](const char* name) { return glGetUniformLocation(m_program, name); };
        m_at          = {.projection = at("projection"),
                         .size       = at("size"),
                         .window     = at("window"),
                         .form       = at("form"),
                         .tile       = at("tile"),
                         .tileRadius = at("tileRadius"),
                         .neckEnds   = at("neckEnds"),
                         .neckRadii  = at("neckRadii"),
                         .necks      = at("necks"),
                         .picture    = at("picture"),
                         .pictureUv  = at("pictureUv"),
                         .backdrop   = at("backdrop"),
                         .backdropUv = at("backdropUv"),
                         .tint       = at("tint"),
                         .edge       = at("edge"),
                         .grain      = at("grain"),
                         .look       = at("look"),
                         .mist       = at("mist"),
                         .aa         = at("aa")};
        m_softenAt    = {.source = glGetUniformLocation(m_soften, "source"), .uv = glGetUniformLocation(m_soften, "uv"), .step = glGetUniformLocation(m_soften, "stride")};
        return true;
    }

    void Program::drop() {
        if (m_program != 0)
            glDeleteProgram(m_program);
        if (m_soften != 0)
            glDeleteProgram(m_soften);
        if (m_array != 0)
            glDeleteVertexArrays(1, &m_array);
        if (m_vertices != 0)
            glDeleteBuffers(1, &m_vertices);
        m_program = m_soften = m_array = m_vertices = 0;
    }

    void Program::draw(const Frame& frame) {
        if (!ready())
            return;
        const auto& s = frame.shape;
        const auto& b = s.bounds;
        if (b.w <= 0 || b.h <= 0)
            return;
        glUseProgram(m_program);
        glUniformMatrix3fv(m_at.projection, 1, GL_TRUE, frame.projection.data());
        glUniform2f(m_at.size, f(b.w), f(b.h));
        const auto body = [&b](GLint at, const Box& box) {
            glUniform4f(at, f(box.x + (box.w / 2) - b.x), f(box.y + (box.h / 2) - b.y), f(box.w / 2), f(box.h / 2));
        };
        body(m_at.window, s.window.box);
        glUniform4f(m_at.form, f(s.window.radius), f(s.margin), frame.picture.texture != 0 ? s.picture : 0.F, s.outside);
        body(m_at.tile, s.tile.box);
        glUniform1f(m_at.tileRadius, f(s.tile.radius));
        std::array<float, 8> ends{};
        std::array<float, 6> radii{};
        for (std::size_t i = 0; i < s.neckCount; ++i) {
            const auto& n   = s.necks.at(i);
            ends.at(i * 4)  = f(n.a.x - b.x);
            ends.at(i * 4 + 1)  = f(n.a.y - b.y);
            ends.at(i * 4 + 2)  = f(n.b.x - b.x);
            ends.at(i * 4 + 3)  = f(n.b.y - b.y);
            radii.at(i * 3) = f(n.ra);
            radii.at(i * 3 + 1) = f(n.rb);
            radii.at(i * 3 + 2) = f(n.pinch);
        }
        glUniform4fv(m_at.neckEnds, 2, ends.data());
        glUniform3fv(m_at.neckRadii, 2, radii.data());
        glUniform1i(m_at.necks, static_cast<GLint>(s.neckCount));

        // The picture covers `picture.box` with the window at its place: moved and scaled as the window's box is.
        const Box shown = pictureBox(frame.window, s.window);
        Picture   moved = frame.picture;
        moved.box       = gf::minimize::mapBox(frame.picture.box, frame.window, shown);
        const auto puv  = uvOf(b, moved);
        glUniform4fv(m_at.pictureUv, 1, puv.data());
        const auto buv = uvOf(b, frame.backdrop);
        glUniform4fv(m_at.backdropUv, 1, buv.data());

        const auto& l = frame.look;
        glUniform3fv(m_at.tint, 1, l.tint.data());
        glUniform4f(m_at.edge, l.edge[0], l.edge[1], l.edge[2], l.edgeAlpha);
        glUniform4f(m_at.grain, l.grain[0], l.grain[1], l.grain[2], l.grainAlpha);
        glUniform4f(m_at.look, l.density, l.saturation, l.shadow, f(kShadow));
        glUniform3f(m_at.mist, s.mist, f(s.melt), frame.backdrop.texture != 0 ? 1.F : 0.F);
        glUniform1f(m_at.aa, f(0.75 / std::max(frame.scale, 0.1)));
        glUniform1i(m_at.picture, 0);
        glUniform1i(m_at.backdrop, 1);
        if (frame.backdrop.texture != 0)
            bindTexture(GL_TEXTURE1, frame.backdrop.texture);
        bindTexture(GL_TEXTURE0, frame.picture.texture);
        glBindVertexArray(m_array);
        glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
    }

    GLuint Program::soften(const Picture& source, const Box& box, int side) {
        if (!ready() || side < 1 || source.texture == 0)
            return 0;
        std::array<GLuint, 2> textures{};
        std::array<GLuint, 2> buffers{};
        glGenTextures(2, textures.data());
        glGenFramebuffers(2, buffers.data());
        bool ok = true;
        for (std::size_t i = 0; i < 2; ++i) {
            bindTexture(GL_TEXTURE0, textures.at(i));
            glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, side, side, 0, GL_RGBA, GL_UNSIGNED_BYTE, nullptr);
            glBindFramebuffer(GL_FRAMEBUFFER, buffers.at(i));
            glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, textures.at(i), 0);
            ok = ok && glCheckFramebufferStatus(GL_FRAMEBUFFER) == GL_FRAMEBUFFER_COMPLETE;
        }
        if (ok) {
            glViewport(0, 0, side, side);
            glDisable(GL_SCISSOR_TEST);
            glDisable(GL_BLEND);
            glUseProgram(m_soften);
            constexpr std::array<float, 9> kWhole{2, 0, -1, 0, 2, -1, 0, 0, 1};
            glUniformMatrix3fv(glGetUniformLocation(m_soften, "projection"), 1, GL_TRUE, kWhole.data());
            glUniform2f(glGetUniformLocation(m_soften, "size"), 1.F, 1.F);
            glUniform1i(m_softenAt.source, 0);
            glBindVertexArray(m_array);
            // Across the source, then down and across the small copy.
            const Box  unit{0, 0, 1, 1};
            const auto from = uvOf(Box{box.x, box.y, 1, 1}, source);
            const struct {
                GLuint               texture, into;
                std::array<float, 4> uv;
                float                x, y;
            } passes[] = {
                {source.texture, buffers[0], {from[0] * f(box.w), from[1] * f(box.h), from[2], from[3]}, std::abs(from[0]) * f(box.w) / f(side), 0},
                {textures[0], buffers[1], uvOf(unit, Picture{.texture = 0, .box = unit}), 0, 1.F / f(side)},
                {textures[1], buffers[0], uvOf(unit, Picture{.texture = 0, .box = unit}), 1.F / f(side), 0},
                {textures[0], buffers[1], uvOf(unit, Picture{.texture = 0, .box = unit}), 0, 1.F / f(side)},
            };
            for (const auto& p : passes) {
                glBindFramebuffer(GL_FRAMEBUFFER, p.into);
                bindTexture(GL_TEXTURE0, p.texture);
                glUniform4fv(m_softenAt.uv, 1, p.uv.data());
                glUniform2f(m_softenAt.step, p.x, p.y);
                glDrawArrays(GL_TRIANGLE_STRIP, 0, 4);
            }
        }
        glDeleteFramebuffers(2, buffers.data());
        glDeleteTextures(1, &textures[0]);
        if (!ok) {
            glDeleteTextures(1, &textures[1]);
            return 0;
        }
        return textures[1];
    }

} // namespace gf::drop
