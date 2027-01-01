#include "DropDraw.hpp"

#include "CapturePrivacy.hpp"
#include "DropProgram.hpp"
#include "Plugin.hpp"
#include "core/Theme.hpp"
#include "core/ThemeTokens.hpp"

#include <hyprland/src/output/Monitor.hpp>
#include <hyprland/src/render/OpenGL.hpp>
#include <hyprland/src/render/Renderer.hpp>

#include <algorithm>
#include <array>
#include <cmath>
#include <format>
#include <string>
#include <utility>

namespace gf::dropper {

    namespace tk = gf::theme::tokens;

    namespace {
        constexpr const char* kPassName = "CGrassfieldDropElement";
        // The backdrop's copy: small enough to cost nothing, soft enough that nothing in it can be read.
        constexpr int kBackdropSide = 64;
        // glGetError waits for the driver: the first draws of a load are checked, then one in kCheckEvery.
        constexpr uint64_t kCheckFirst = 32;
        constexpr uint64_t kCheckEvery = 60;
        constexpr int      kMostErrors = 8; // never a loop on a lost context

        struct SState {
            drop::Program program;
            drop::Style   style;
            bool          failed = false;
            uint64_t      drawn  = 0;
        };

        // Constructed on first use inside a guarded call (R13). Emptied by stop() before dlclose.
        SState& st() {
            static SState s;
            return s;
        }

        bool rendererIsGl() {
            return g_pHyprRenderer && g_pHyprRenderer->type() == Render::IHyprRenderer::RT_GL && Render::GL::g_pHyprOpenGL;
        }

        GLenum firstError() {
            GLenum first = GL_NO_ERROR;
            for (int i = 0; i < kMostErrors; ++i) {
                const GLenum error = glGetError();
                if (error == GL_NO_ERROR)
                    break;
                if (first == GL_NO_ERROR)
                    first = error;
            }
            return first;
        }

        // What a draw of ours changes, put back after it: Hyprland remembers what it set and does not ask GL again.
        class CSavedState {
          public:
            CSavedState() {
                glGetIntegerv(GL_CURRENT_PROGRAM, &m_program);
                glGetIntegerv(GL_VERTEX_ARRAY_BINDING, &m_array);
                glGetIntegerv(GL_ARRAY_BUFFER_BINDING, &m_buffer);
                glGetIntegerv(GL_ACTIVE_TEXTURE, &m_unit);
                for (std::size_t i = 0; i < m_textures.size(); ++i) {
                    glActiveTexture(GL_TEXTURE0 + static_cast<GLenum>(i));
                    glGetIntegerv(GL_TEXTURE_BINDING_2D, &m_textures.at(i));
                }
                glGetIntegerv(GL_DRAW_FRAMEBUFFER_BINDING, &m_drawTo);
                glGetIntegerv(GL_READ_FRAMEBUFFER_BINDING, &m_readFrom);
                glGetIntegerv(GL_VIEWPORT, m_viewport.data());
                m_blend   = glIsEnabled(GL_BLEND);
                m_scissor = glIsEnabled(GL_SCISSOR_TEST);
                glGetIntegerv(GL_BLEND_SRC_RGB, &m_func[0]);
                glGetIntegerv(GL_BLEND_DST_RGB, &m_func[1]);
                glGetIntegerv(GL_BLEND_SRC_ALPHA, &m_func[2]);
                glGetIntegerv(GL_BLEND_DST_ALPHA, &m_func[3]);
            }
            ~CSavedState() {
                const auto on = [](GLenum what, GLboolean was) { was == GL_TRUE ? glEnable(what) : glDisable(what); };
                on(GL_BLEND, m_blend);
                on(GL_SCISSOR_TEST, m_scissor);
                glBlendFuncSeparate(static_cast<GLenum>(m_func[0]), static_cast<GLenum>(m_func[1]), static_cast<GLenum>(m_func[2]), static_cast<GLenum>(m_func[3]));
                glBindFramebuffer(GL_DRAW_FRAMEBUFFER, static_cast<GLuint>(m_drawTo));
                glBindFramebuffer(GL_READ_FRAMEBUFFER, static_cast<GLuint>(m_readFrom));
                glViewport(m_viewport[0], m_viewport[1], m_viewport[2], m_viewport[3]);
                glBindVertexArray(static_cast<GLuint>(m_array));
                glBindBuffer(GL_ARRAY_BUFFER, static_cast<GLuint>(m_buffer));
                for (std::size_t i = 0; i < m_textures.size(); ++i) {
                    glActiveTexture(GL_TEXTURE0 + static_cast<GLenum>(i));
                    glBindTexture(GL_TEXTURE_2D, static_cast<GLuint>(m_textures.at(i)));
                }
                glActiveTexture(static_cast<GLenum>(m_unit));
                glUseProgram(static_cast<GLuint>(m_program));
            }
            CSavedState(const CSavedState&)            = delete;
            CSavedState& operator=(const CSavedState&) = delete;
            CSavedState(CSavedState&&)                 = delete;
            CSavedState& operator=(CSavedState&&)      = delete;

          private:
            GLint                m_program = 0, m_array = 0, m_buffer = 0, m_unit = GL_TEXTURE0, m_drawTo = 0, m_readFrom = 0;
            std::array<GLint, 2> m_textures{};
            std::array<GLint, 4> m_viewport{}, m_func{};
            GLboolean            m_blend = GL_FALSE, m_scissor = GL_FALSE;
        };

        bool ready() {
            auto& s = st();
            if (s.failed || !rendererIsGl())
                return false;
            if (s.program.ready())
                return true;
            const CSavedState saved; // make() binds its own objects
            std::string       why;
            if (s.program.make(why))
                return true;
            disable(why);
            return false;
        }

        float f32(double v) {
            return static_cast<float>(v);
        }

        drop::Look look() {
            const bool dark = gf::state().appearance.current == gf::theme::Appearance::Dark;
            const auto rgb  = [](gf::theme::Rgba c) { return std::array<float, 3>{c.r, c.g, c.b}; };
            const auto f    = [](double v) { return static_cast<float>(v); };
            const auto mist = dark ? tk::kMistClassDockDark : tk::kMistClassDockLight;
            return drop::Look{.tint       = rgb(gf::theme::fromHex(dark ? tk::kMistTintDark : tk::kMistTintLight)),
                              .edge       = dark ? std::array<float, 3>{1.F, 1.F, 1.F} : rgb(gf::theme::fromHex(tk::kColorBrandForest)),
                              .grain      = rgb(gf::theme::fromHex(dark ? tk::kMistGrainDark : tk::kMistGrainLight)),
                              .density    = st().style.plain ? 1.F : f(mist),
                              .edgeAlpha  = f(dark ? tk::kMistEdgeOpacityDark : tk::kMistEdgeOpacityLight),
                              .grainAlpha = f(dark ? tk::kMistGrainStrengthDark : tk::kMistGrainStrengthLight),
                              .saturation = f(tk::kMistSaturation),
                              .shadow     = f(tk::kShadowMenuOpacity)};
        }

        drop::Box monitorBox(const PHLMONITOR& mon) {
            return drop::Box{mon->m_position.x, mon->m_position.y, mon->m_transformedSize.x / mon->m_scale, mon->m_transformedSize.y / mon->m_scale};
        }

        // What is already drawn under the drop, once. While the display is captured nothing is taken: a window hidden from captures could
        // be in it, however soft (SEC-01), so it is asked for as if one were. A frame that draws straight into its output has no picture
        // to take: a plain Mist.
        void takeBackdrop(const SDrop& d, const PHLMONITOR& mon, gf::compat::RenderContext& ctx) {
            if (!d.backdrop || d.backdrop->taken)
                return;
            d.backdrop->taken = true;
            if (st().style.plain || !gf::capturePrivacy::mayDrawContent(true, mon))
                return;
            const auto& main = gf::compat::renderData(ctx).mainFB;
            const auto  tex  = main && main->m_size == mon->m_transformedSize ? main->getTexture() : nullptr;
            if (!tex || tex->m_texID == 0)
                return;
            // The part of the path that is on this display.
            const auto   all = monitorBox(mon);
            const double x0 = std::max(all.x, d.path.x), y0 = std::max(all.y, d.path.y);
            const double x1 = std::min(all.x + all.w, d.path.x + d.path.w), y1 = std::min(all.y + all.h, d.path.y + d.path.h);
            if (x1 - x0 < 1 || y1 - y0 < 1)
                return;
            const drop::Box part{x0, y0, x1 - x0, y1 - y0};
            d.backdrop->texture = st().program.soften(drop::Picture{.texture = tex->m_texID, .box = all}, part, kBackdropSide);
            d.backdrop->box     = part;
        }

        // The drop, on whatever is bound, with the projection of the frame. The scissor is the caller's.
        void drawNow(const SDrop& d, const PHLMONITOR& mon, gf::compat::RenderContext& ctx) {
            const auto& b = d.shape.bounds;
            const CBox  px{(b.x - mon->m_position.x) * mon->m_scale, (b.y - mon->m_position.y) * mon->m_scale, b.w * mon->m_scale, b.h * mon->m_scale};
            const auto  picture = d.picture ? d.picture->getTexture() : nullptr;
            // SEC-01: a window hidden from captures is Mist alone while the display is captured, on screen too (core/CapturePrivacy.hpp).
            const bool  show = picture && picture->m_texID != 0 && gf::capturePrivacy::mayDrawContent(d.noScreenShare, mon);
            drop::Frame frame;
            frame.shape   = d.shape;
            frame.window  = d.window;
            frame.picture = drop::Picture{.texture = show ? picture->m_texID : 0, .box = d.pictureBox, .flipped = d.snapshot && gf::compat::kSnapshotsUpsideDown};
            // A capture that starts in the middle of the drop does not get what was taken before it.
            if (d.backdrop && d.backdrop->texture != 0 && gf::capturePrivacy::mayDrawContent(true, mon))
                frame.backdrop = drop::Picture{.texture = d.backdrop->texture, .box = d.backdrop->box};
            frame.look  = look();
            if (d.bridge) { // no copy of what is behind, which changes at each step of the drag: the Mist lets a little of it through
                frame.look.shadow = 0.F;
                frame.shape.mist  = st().style.plain ? 1.F : f32(tk::kTilingJoinMist);
            }
            frame.scale = mon->m_scale;
            const auto matrix = gf::compat::projectBoxToTarget(ctx, px, HYPRUTILS_TRANSFORM_NORMAL).getMatrix();
            std::ranges::copy(matrix, frame.projection.begin());
            glEnable(GL_BLEND);
            glBlendFunc(GL_ONE, GL_ONE_MINUS_SRC_ALPHA);
            st().program.draw(frame);
        }

        // Counts a draw; `check` runs with the errors of others cleared first.
        template <typename F>
        void checked(F&& draw) {
            auto& s = st();
            ++s.drawn;
            const bool check = s.drawn <= kCheckFirst || s.drawn % kCheckEvery == 0;
            if (check)
                (void)firstError();
            draw();
            if (const GLenum error = check ? firstError() : GL_NO_ERROR; error != GL_NO_ERROR)
                disable(std::format("GL error 0x{:x}", error));
        }

        class CDropElement final : public gf::compat::CCustomPassElement {
          public:
            CDropElement(SDrop&& d, const drop::Box& local) : m_drop(std::move(d)), m_local(local) {}

            void drawGf() override {
                gf::guarded("drop draw", [this] {
                    auto&      ctx = gf::compat::currentContext();
                    const auto mon = gf::compat::renderMonitor(ctx);
                    if (!mon || !ready())
                        return;
                    // Only what this frame repaints: anything drawn beside it would stay on the display.
                    CRegion damage = gf::compat::renderData(ctx).damage.copy();
                    damage.intersect(CBox{m_local.x, m_local.y, m_local.w, m_local.h}.scale(mon->m_scale).expand(1.0));
                    if (damage.empty())
                        return;
                    checked([&] {
                        {
                            const CSavedState saved;
                            takeBackdrop(m_drop, mon, ctx);
                        }
                        const CSavedState saved;
                        damage.forEachRect([&](const pixman_box32_t& rect) {
                            gf::compat::scissor(ctx, &rect);
                            drawNow(m_drop, mon, ctx);
                        });
                    });
                    g_pHyprRenderer->disableScissor();
                });
            }
            std::optional<CBox> boundingBoxGf() override {
                return CBox{m_local.x, m_local.y, m_local.w, m_local.h};
            }
            const char* passName() override {
                return kPassName;
            }

          private:
            SDrop     m_drop;
            drop::Box m_local; // its bounds, monitor-local logical
        };
    } // namespace

    CBackdrop::~CBackdrop() {
        if (texture == 0 || !rendererIsGl())
            return;
        Render::GL::g_pHyprOpenGL->makeEGLCurrent();
        glDeleteTextures(1, &texture);
    }

    bool usableOn(const PHLMONITOR& mon) {
        return mon && !st().failed && rendererIsGl() && !mon->needsCM();
    }

    drop::Style style() {
        return st().style;
    }

    void setStyle(drop::Style style) {
        st().style = style;
    }

    void disable(std::string_view why) {
        auto& s = st();
        if (!s.failed)
            gf::log(Log::ERR, "drop: not drawn any more ({}); windows fold and sprout instead", why);
        s.failed = true;
    }

    transform::Output drawTransformed(const SDrop& drop, const transform::Input& in, bool& warnedNoBuffer, uint64_t address) {
        return transform::drawCustom(drop.shape.bounds, in, warnedNoBuffer, address, [&](gf::compat::RenderContext& ctx) {
            if (!ready())
                return;
            checked([&] {
                {
                    const CSavedState saved;
                    takeBackdrop(drop, in.monitor, ctx);
                }
                const CSavedState saved;
                glDisable(GL_SCISSOR_TEST);
                drawNow(drop, in.monitor, ctx);
            });
        });
    }

    void add(SDrop&& drop) {
        const auto mon = gf::compat::renderMonitor();
        if (!mon)
            return;
        const auto&     b = drop.shape.bounds;
        const drop::Box local{b.x - mon->m_position.x, b.y - mon->m_position.y, b.w, b.h};
        gf::compat::addPassElement(makeUnique<CDropElement>(std::move(drop), local));
    }

    void stop() {
        auto& s = st();
        gf::compat::removeQueuedPassElements(kPassName);
        if (rendererIsGl()) {
            Render::GL::g_pHyprOpenGL->makeEGLCurrent();
            s.program.drop();
        }
        s.program = {};
        s.style   = {};
        s.failed  = false;
        s.drawn   = 0;
    }

} // namespace gf::dropper
