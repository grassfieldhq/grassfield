// The drop's drawing (ADR-0126; src/DropProgram.cpp) without a compositor: its shader compiles, draws where core/Drop.hpp says and nothing
// beside, shows the window's own pixels at the end, and leaves no OpenGL error. On a surfaceless EGL display (Mesa's software renderer in
// the checks' containers); skipped where there is none.

#include "DropProgram.hpp"
#include "core/Join.hpp"

#include <EGL/egl.h>
#include <EGL/eglext.h>
#include <GLES3/gl32.h>
#include <gtest/gtest.h>

#include <algorithm>
#include <array>
#include <cstddef>
#include <cstdint>
#include <string>
#include <vector>

using namespace gf::drop;

namespace {
    constexpr int WIDTH = 400, HEIGHT = 300;
    constexpr Box MONITOR{0, 0, WIDTH, HEIGHT};
    constexpr Box WINDOW{100, 30, 200, 140};
    constexpr Box TILE{180, 250, 40, 40};

    using Pixel = std::array<uint8_t, 4>;
    constexpr Pixel RED{255, 0, 0, 255};
    constexpr Pixel GREY{120, 120, 120, 255};

    class DropProgram : public ::testing::Test {
      protected:
        void SetUp() override {
#ifdef __SANITIZE_ADDRESS__
            GTEST_SKIP() << "the OpenGL driver's own allocations are not ours to judge";
#endif
            const auto display = reinterpret_cast<PFNEGLGETPLATFORMDISPLAYEXTPROC>(eglGetProcAddress("eglGetPlatformDisplayEXT"));
            m_display          = display ? display(EGL_PLATFORM_SURFACELESS_MESA, EGL_DEFAULT_DISPLAY, nullptr) : EGL_NO_DISPLAY;
            if (m_display == EGL_NO_DISPLAY || eglInitialize(m_display, nullptr, nullptr) != EGL_TRUE || eglBindAPI(EGL_OPENGL_ES_API) != EGL_TRUE)
                GTEST_SKIP() << "no surfaceless EGL display";
            constexpr std::array<EGLint, 5> attributes{EGL_CONTEXT_MAJOR_VERSION, 3, EGL_CONTEXT_MINOR_VERSION, 2, EGL_NONE};
            m_context = eglCreateContext(m_display, EGL_NO_CONFIG_KHR, EGL_NO_CONTEXT, attributes.data());
            if (m_context == EGL_NO_CONTEXT || eglMakeCurrent(m_display, EGL_NO_SURFACE, EGL_NO_SURFACE, m_context) != EGL_TRUE)
                GTEST_SKIP() << "no OpenGL ES 3.2";
            std::string why;
            ASSERT_TRUE(m_program.make(why)) << why;
            m_out = texture(std::vector<Pixel>(static_cast<std::size_t>(WIDTH) * HEIGHT, GREY));
            glGenFramebuffers(1, &m_frame);
            glBindFramebuffer(GL_FRAMEBUFFER, m_frame);
            glFramebufferTexture2D(GL_FRAMEBUFFER, GL_COLOR_ATTACHMENT0, GL_TEXTURE_2D, m_out, 0);
            ASSERT_EQ(glCheckFramebufferStatus(GL_FRAMEBUFFER), static_cast<GLenum>(GL_FRAMEBUFFER_COMPLETE));
            // The window, red, where it is on a picture of the whole display.
            std::vector<Pixel> window(static_cast<std::size_t>(WIDTH) * HEIGHT, Pixel{0, 0, 0, 0});
            for (int y = static_cast<int>(WINDOW.y); y < static_cast<int>(WINDOW.y + WINDOW.h); ++y)
                for (int x = static_cast<int>(WINDOW.x); x < static_cast<int>(WINDOW.x + WINDOW.w); ++x)
                    window.at((static_cast<std::size_t>(y) * WIDTH) + static_cast<std::size_t>(x)) = RED;
            m_window = texture(window);
            glViewport(0, 0, WIDTH, HEIGHT);
            glEnable(GL_BLEND);
            glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
        }

        void TearDown() override {
            if (m_context == EGL_NO_CONTEXT)
                return;
            m_program.drop();
            eglMakeCurrent(m_display, EGL_NO_SURFACE, EGL_NO_SURFACE, EGL_NO_CONTEXT);
            eglDestroyContext(m_display, m_context);
        }

        static GLuint texture(const std::vector<Pixel>& pixels) {
            GLuint id = 0;
            glGenTextures(1, &id);
            glBindTexture(GL_TEXTURE_2D, id);
            glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA8, WIDTH, HEIGHT, 0, GL_RGBA, GL_UNSIGNED_BYTE, pixels.data());
            return id;
        }

        // The drop at `place` on grey; the pixels, the first row the display's top.
        std::vector<Pixel> drawn(double place, GLuint picture) {
            return drawn(shapeAt(WINDOW, 12, TILE, place), picture);
        }

        std::vector<Pixel> drawn(const Shape& shape, GLuint picture) {
            glBindFramebuffer(GL_FRAMEBUFFER, m_frame);
            glClearColor(GREY[0] / 255.F, GREY[1] / 255.F, GREY[2] / 255.F, 1.F);
            glClear(GL_COLOR_BUFFER_BIT);
            Frame frame;
            frame.shape   = shape;
            frame.window  = WINDOW;
            frame.picture = Picture{.texture = picture, .box = MONITOR};
            frame.look    = Look{.tint = {0, 0, 1}, .edge = {1, 1, 1}, .grain = {1, 1, 1}, .density = 1, .edgeAlpha = 0, .grainAlpha = 0, .saturation = 1, .shadow = 0};
            frame.scale   = 1;
            const auto& b = frame.shape.bounds;
            const auto  f = [](double v) { return static_cast<float>(v); };
            frame.projection = {f(2 * b.w / WIDTH), 0, f((2 * b.x / WIDTH) - 1), 0, f(2 * b.h / HEIGHT), f((2 * b.y / HEIGHT) - 1), 0, 0, 1};
            m_program.draw(frame);
            std::vector<Pixel> out(static_cast<std::size_t>(WIDTH) * HEIGHT);
            glReadPixels(0, 0, WIDTH, HEIGHT, GL_RGBA, GL_UNSIGNED_BYTE, out.data());
            EXPECT_EQ(glGetError(), static_cast<GLenum>(GL_NO_ERROR));
            return out;
        }

        static Pixel at(const std::vector<Pixel>& pixels, double x, double y) {
            return pixels.at((static_cast<std::size_t>(y) * WIDTH) + static_cast<std::size_t>(x));
        }

        GLuint m_window = 0;

      private:
        EGLDisplay    m_display = EGL_NO_DISPLAY;
        EGLContext    m_context = EGL_NO_CONTEXT;
        Program       m_program;
        GLuint        m_out = 0, m_frame = 0;
    };
} // namespace

TEST_F(DropProgram, DrawsNothingOutsideItsBounds) {
    for (const double place : {0.1, 0.35, 0.55, 0.8, 1.0}) {
        const auto pixels = drawn(place, m_window);
        const auto b      = shapeAt(WINDOW, 12, TILE, place).bounds;
        int        beside = 0;
        for (int y = 0; y < HEIGHT; ++y)
            for (int x = 0; x < WIDTH; ++x)
                if ((x + 1 < b.x || x - 1 > b.x + b.w || y + 1 < b.y || y - 1 > b.y + b.h) && at(pixels, x, y) != GREY)
                    ++beside;
        EXPECT_EQ(beside, 0) << place;
    }
}

TEST_F(DropProgram, IsMistFirstAndTheWindowAtTheEnd) {
    constexpr double FIRST = 0.05;
    ASSERT_EQ(shapeAt(WINDOW, 12, TILE, FIRST).picture, 0.F);
    const auto start = drawn(FIRST, m_window);
    const auto body  = shapeAt(WINDOW, 12, TILE, FIRST).window.box;
    EXPECT_EQ(at(start, body.x + (body.w / 2), body.y + (body.h / 2)), (Pixel{0, 0, 255, 255})) << "the Mist alone, its tint";
    const auto end = drawn(1, m_window);
    EXPECT_EQ(at(end, 200, 100), RED);
    EXPECT_EQ(at(end, WINDOW.x + 1, 100), RED) << "to its very edge";
    EXPECT_EQ(at(end, TILE.x + (TILE.w / 2), TILE.y + (TILE.h / 2)), GREY) << "nothing left at the icon";
}

// Where the neck breaks its two ends meet at a thread: melted into each other they made a bead there, all at once.
TEST_F(DropProgram, LetsGoWithoutABead) {
    double broken = 0; // the first place with two ends
    for (int i = 0; i <= 1000 && broken <= 0; ++i)
        if (shapeAt(WINDOW, 12, TILE, i / 1000.0).neckCount == 2)
            broken = i / 1000.0;
    ASSERT_GT(broken, 0);
    const auto y     = shapeAt(WINDOW, 12, TILE, broken).necks[0].b.y;
    const auto width = [&](double place) {
        const auto pixels = drawn(place, m_window);
        int        wide   = 0;
        for (int x = 0; x < WIDTH; ++x)
            if (at(pixels, x, y) != GREY)
                ++wide;
        return wide;
    };
    const int before = width(broken - 0.002);
    EXPECT_GT(before, 0);
    EXPECT_LE(width(broken), before);
    EXPECT_LE(width(broken + 0.01), before);
}

// The bridge between two windows that are being joined (core/Join.hpp): whole in its middle, closed by its own curve at both ends. Two sides
// nearer than the reach of the melt ran into each other on their own, and the Mist ended where the drawing was cut.
TEST_F(DropProgram, ABridgeEndsBeforeItsBounds) {
    constexpr gf::tiling::Rect STILL{40, 20, 150, 260};
    for (const double gap : {3.0, 6.0, 10.0, 14.0, 18.0, 22.0}) {
        const gf::tiling::Rect moved{STILL.x + STILL.w + gap, 20, 150, 260};
        const auto             shape  = gf::tiling::bridgeAt(STILL, moved, gf::tiling::JoinSide::Right);
        const auto             pixels = drawn(shape, 0);
        const auto&            b      = shape.bounds;
        ASSERT_LT(b.h, STILL.h) << gap;
        EXPECT_NE(at(pixels, b.x + (b.w / 2), b.y + (b.h / 2)), GREY) << gap;
        for (const double y : {b.y + 1, b.y + b.h - 2})
            for (double x = b.x + 1; x < b.x + b.w - 1; ++x)
                EXPECT_EQ(at(pixels, x, y), GREY) << gap << ": " << x - b.x << ", " << y - b.y;
    }
}

TEST_F(DropProgram, HidesAWindowThatMayNotBeShown) {
    // SEC-01: no picture is given while the display is captured; the drop is Mist to its end.
    for (const double place : {0.4, 0.7, 0.95}) {
        const auto pixels = drawn(place, 0);
        EXPECT_FALSE(std::ranges::any_of(pixels, [](const Pixel& p) { return p[0] > 200 && p[1] < 60; })) << place;
    }
}
