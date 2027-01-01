#pragma once

// The drop's drawing (ADR-0126): one GLES 3 program that adds the window's outline, the Mist behind the icon and the neck into one
// distance field, fills it with Highland Mist over a softened copy of what is behind, and cuts the window's picture by its outline.
// No Hyprland here: src/DropDraw.cpp gives it the textures and the projection, and compositor/tests/DropProgramTest.cpp runs it on
// a surfaceless context. Every call needs the GL context current; the caller keeps and puts back the bindings.

#include "core/Drop.hpp"

#include <GLES3/gl32.h>

#include <array>
#include <string>

namespace gf::drop {

    // A texture and where it is: the layout box its whole area covers. `flipped`: its first row is the bottom one.
    struct Picture {
        GLuint texture = 0;
        Box    box;
        bool   flipped = false;
    };

    // The Mist's look (docs/design-system.md section 4), for the appearance the shell gave.
    struct Look {
        std::array<float, 3> tint{};
        std::array<float, 3> edge{};
        std::array<float, 3> grain{};
        float                density    = 1.F; // the tint over the backdrop; 1 without a backdrop
        float                edgeAlpha  = 0.F;
        float                grainAlpha = 0.F;
        float                saturation = 1.F;
        float                shadow     = 0.F;
    };

    struct Frame {
        Shape                shape;
        Box                  window; // the window's visible box, what `picture` shows of it at its place
        Picture              picture;
        Picture              backdrop; // texture 0: a plain Mist
        Look                 look;
        double               scale = 1;   // device pixels per layout pixel
        std::array<float, 9> projection{}; // the unit square of shape.bounds to clip space, row by row
    };

    class Program {
      public:
        // Compiles once. False with the reason in `why`: nothing can be drawn, and nothing is kept.
        bool make(std::string& why);
        bool ready() const {
            return m_program != 0;
        }
        void draw(const Frame& frame);
        void drop();

        // `source` softened into `into`, a texture of `side` x `side` pixels made here (0: it failed). `source` covers `sourceBox`, of which
        // `box` is taken. The caller deletes it.
        GLuint soften(const Picture& source, const Box& box, int side);

      private:
        GLuint m_program = 0, m_soften = 0, m_array = 0, m_vertices = 0;
        struct {
            GLint projection = -1, size = -1, window = -1, form = -1, tile = -1, tileRadius = -1, neckEnds = -1, neckRadii = -1, necks = -1, picture = -1,
                  pictureUv = -1, backdrop = -1, backdropUv = -1, tint = -1, edge = -1, grain = -1, look = -1, mist = -1, aa = -1;
        } m_at;
        struct {
            GLint source = -1, uv = -1, step = -1;
        } m_softenAt;
    };

} // namespace gf::drop
