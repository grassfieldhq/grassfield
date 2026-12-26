#include "ClientChrome.hpp"

#include <algorithm>
#include <array>
#include <cmath>

namespace gf::chrome {

    bool hasTag(const std::set<std::string>& tags, std::string_view name) {
        return std::ranges::any_of(tags, [name](const std::string& tag) {
            std::string_view held = tag;
            if (held.ends_with('*'))
                held.remove_suffix(1);
            return held == name;
        });
    }

    bool hasClientChromeTag(const std::set<std::string>& tags) {
        return hasTag(tags, kTag);
    }

    bool csdChrome(bool marked, bool noAppId, bool clientHasMarkedWindow) {
        return marked || (noAppId && clientHasMarkedWindow);
    }

    double band(bool clientChrome) {
        return clientChrome ? 0.0 : theme::kTitlebarHeight;
    }

    double band(bool clientChrome, bool splitMember) {
        return splitMember ? 0.0 : band(clientChrome);
    }

    bool drawsOwnTitlebar(const DecorationRequest& request) {
        if (request.kdeObject && request.kdeRequested == kKdeModeClient)
            return true; // a GTK header bar
        if (request.csdChrome && request.xdgObject)
            return request.xdgRequested == kXdgModeClientSide; // P9c: Chromium's own frame, or its system title bar
        if (request.chromium && request.xdgObject)
            return request.xdgRequested == kXdgModeClientSide && !request.fixedSize;
        if (request.xdgObject || request.kdeObject)
            return false; // a request that proves no bar (xdg client_side included) or a server-side one
        // A manager bound and no decoration object at all in the client: Qt's frameless window. It draws its own title bar only
        // with a frame of its own (Telegram's shadow margins); one that draws nothing keeps the plugin's (R7-REQ-01). An object
        // the client holds that was not found for this toplevel (another of its windows, or a Hyprland whose private map
        // changed) proves nothing.
        return request.managerBound && !request.clientHasObject && request.framed;
    }

    std::string enginePakPath(std::string_view exe, int pid) {
        constexpr std::string_view kDeleted = " (deleted)";
        if (exe.ends_with(kDeleted))
            exe.remove_suffix(kDeleted.size());
        const auto slash = exe.rfind('/');
        if (pid <= 0 || !exe.starts_with('/') || slash == std::string_view::npos)
            return "";
        return "/proc/" + std::to_string(pid) + "/root" + std::string{exe.substr(0, slash)} + "/chrome_100_percent.pak";
    }

    bool isWebApp(std::string_view appId) {
        // "chrome-example.com__-Default", "msedge-<site>__-Profile_1", "crx_<id>".
        const bool browser = std::ranges::any_of(std::array<std::string_view, 4>{"chrome-", "msedge-", "brave-", "vivaldi-"}, [appId](std::string_view p) { return appId.starts_with(p); });
        return appId.starts_with("crx_") || (browser && (appId.contains("-Default") || appId.contains("-Profile")));
    }

    bool asksForFrame(bool kdeManager, bool xdgManager, bool clientHasObject, bool framed, FrameRead atMap) {
        return kdeManager && !xdgManager && !clientHasObject && !framed && atMap != FrameRead::Inside;
    }

    bool grewForFrame(const titlebar::Rect& before, const titlebar::Rect& now) {
        const double dw = now.w - before.w, dh = now.h - before.h;
        const double dx = (now.x + (now.w / 2.0)) - (before.x + (before.w / 2.0)), dy = (now.y + (now.h / 2.0)) - (before.y + (before.h / 2.0));
        return dw >= 0.0 && dh >= 0.0 && std::max(dw, dh) > 0.0 && std::max(dw, dh) <= kFrameGrowthMax && std::abs(dx) <= kFrameGrowthMax && std::abs(dy) <= kFrameGrowthMax;
    }

    FrameRead frameRead(const titlebar::Rect& geometry, double surfaceW, double surfaceH) {
        if (!(geometry.w > 0.0) || !(geometry.h > 0.0) || !(surfaceW > 0.0) || !(surfaceH > 0.0))
            return FrameRead::Unknown; // never set, or no surface yet (NaN fails every comparison too)
        const double left   = geometry.x;
        const double top    = geometry.y;
        const double right  = surfaceW - (geometry.x + geometry.w);
        const double bottom = surfaceH - (geometry.y + geometry.h);
        if (!(left >= 0.0) || !(top >= 0.0) || !(right >= 0.0) || !(bottom >= 0.0))
            return FrameRead::Unknown; // reaches outside the surface: between a geometry and its buffer, or a mistake
        return std::max({left, top, right, bottom}) >= kFrameInsetMin ? FrameRead::Inside : FrameRead::Whole;
    }

    void CFrameEvidence::atMap(FrameRead read, bool firstBuffer, bool known) {
        m_framed = read == FrameRead::Inside || known;
        m_kept   = m_framed && firstBuffer;
        m_inside = 0;
        m_whole  = 0;
    }

    bool CFrameEvidence::onCommit(FrameRead read, bool sized) {
        if (m_kept)
            return false; // a frame of its first buffer, or a sustained one: the window's for its life
        switch (read) {
            case FrameRead::Unknown: return false;
            case FrameRead::Inside: {
                m_whole  = 0;
                m_inside = m_inside < kFrameReadsToKeep ? static_cast<uint8_t>(m_inside + 1) : m_inside;
                m_kept   = m_inside >= kFrameReadsToKeep;
                if (m_framed || m_inside < kFrameReadsToChange)
                    return false;
                m_framed = true;
                return true;
            }
            case FrameRead::Whole:
                m_inside = 0;
                if (sized) {
                    m_whole = 0; // its shadow dropped while zoomed or in full screen: not evidence against a frame
                    return false;
                }
                m_whole = m_whole < kFrameReadsToChange ? static_cast<uint8_t>(m_whole + 1) : m_whole;
                if (!m_framed || m_whole < kFrameReadsToChange)
                    return false;
                m_framed = false;
                return true;
        }
        return false;
    }

    void CFrameEvidence::prove() {
        m_framed = m_kept = true;
    }

    bool CFrameEvidence::framed() const {
        return m_framed;
    }

    bool CFrameEvidence::kept() const {
        return m_kept;
    }

    DecorationInterface decorationInterface(std::string_view interfaceName) {
        if (interfaceName == "zxdg_decoration_manager_v1")
            return DecorationInterface::XdgManager;
        if (interfaceName == "org_kde_kwin_server_decoration_manager")
            return DecorationInterface::KdeManager;
        if (interfaceName == "zxdg_toplevel_decoration_v1" || interfaceName == "org_kde_kwin_server_decoration")
            return DecorationInterface::Object;
        return DecorationInterface::Other;
    }

    TagChange tagChange(bool drawsOwn, bool tagged, bool ours) {
        if (drawsOwn)
            return tagged ? TagChange::None : TagChange::Add;
        return ours && tagged ? TagChange::Remove : TagChange::None;
    }

    std::vector<uint32_t> wmCapabilities(bool clientChrome, bool minimizeBridged) {
        std::vector<uint32_t> caps{kCapFullscreen, kCapMaximize};
        if (clientChrome && minimizeBridged)
            caps.push_back(kCapMinimize);
        return caps;
    }

    bool capabilityCandidate(std::string_view interfaceName, int version, bool hasUserData) {
        return interfaceName == "xdg_toplevel" && version >= static_cast<int>(kWmCapabilitiesSince) && hasUserData;
    }

    bool toplevelCandidate(std::string_view interfaceName, bool hasUserData) {
        return interfaceName == "xdg_toplevel" && hasUserData;
    }

    bool needsTell(const CapabilityTell& tell, bool withMinimize) {
        return !tell.unreachable && withMinimize != tell.minimizeTold;
    }

    bool moveAnswersPress(const std::optional<ZoomedPress>& press, uint64_t window, bool buttonHeld, uint64_t nowMs) {
        if (!press || press->window == 0 || press->window != window || !buttonHeld)
            return false;
        return nowMs >= press->timeMs && nowMs - press->timeMs <= kMovePressMaxAgeMs;
    }

    titlebar::Rect unzoomedBox(const ZoomedPress& press, double restoredW, double restoredH, double pointerX, double pointerY) {
        return titlebar::unzoomedDragBox(press.zoomed, restoredW, restoredH, press.x, press.y, pointerX, pointerY);
    }

    ZoomAction zoomAction(bool maximized, bool fullscreen, bool altHeld) {
        if (fullscreen)
            return ZoomAction::LeaveFullscreen;
        if (altHeld)
            return ZoomAction::EnterFullscreen;
        return maximized ? ZoomAction::Unzoom : ZoomAction::Zoom;
    }

    bool zoomGlyphIsArrows(bool altHeld, bool fullscreen) {
        return altHeld || fullscreen;
    }

    bool nextRevealed(bool revealed, const RevealInput& in) {
        if (!in.revealable)
            return false;
        if (in.pressing)
            return revealed; // a press on a light is decided at its release, over the bar; a member's drag holds its bar
        if (!in.onMonitor || in.pointerY < 0.0)
            return false;
        const bool onBand = in.pointerY < in.barTop + theme::kTitlebarHeight + kRevealSlack;
        if (revealed)
            return onBand && !in.overOther; // across the gap between the halves too, until the other half
        return in.inSpan && (in.pointerY <= kRevealEdge || (in.handOver && onBand));
    }

    bool lightAvailableInFullscreen(titlebar::Button button) {
        return button != titlebar::Button::Minimize;
    }

    RevealedPress revealedPress(titlebar::HitTarget hit, bool memberInPlace) {
        if (const auto light = titlebar::buttonForHit(hit))
            return lightAvailableInFullscreen(*light) ? RevealedPress::ArmLight : RevealedPress::Nothing;
        return hit == titlebar::HitTarget::DragArea && memberInPlace ? RevealedPress::MemberDrag : RevealedPress::Nothing;
    }

    bool lightAvailable(titlebar::Button button, bool fullscreen, bool fixedSize, bool sized) {
        if (fullscreen && !lightAvailableInFullscreen(button))
            return false;
        return button != titlebar::Button::Zoom || !fixedSize || sized;
    }

    void CRevealPresses::onPress(uint32_t button, bool onBar) {
        m_owed.erase(button);
        if (onBar)
            m_owed.insert(button);
    }

    bool CRevealPresses::takeRelease(uint32_t button) {
        return m_owed.erase(button) > 0;
    }

    bool CRevealPresses::pressing() const {
        return !m_owed.empty();
    }

    void CRevealPresses::reset() {
        m_owed.clear();
    }

    void CHeldButtons::observe(uint32_t button, bool pressed) {
        if (pressed)
            m_held.insert(button);
        else
            m_held.erase(button);
    }

    bool CHeldButtons::mayTake(uint32_t button, bool hyprlandHoldsNone) {
        if (hyprlandHoldsNone) {
            m_held.clear();
            m_known = true;
        }
        return m_known && !m_held.contains(button);
    }

    bool CHeldButtons::known() const {
        return m_known;
    }

    bool ownsMaximize(bool ready, bool windowTiling, bool clientChrome) {
        return ready && windowTiling && clientChrome;
    }

    bool maximizeEcho(uint64_t armedAtMs, uint64_t nowMs) {
        return armedAtMs != 0 && nowMs >= armedAtMs && nowMs - armedAtMs <= kMaximizeEchoMs;
    }

    void CHeldButtons::reset() {
        m_held.clear();
        m_known = false;
    }

} // namespace gf::chrome
