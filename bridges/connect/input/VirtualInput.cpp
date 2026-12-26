#include "VirtualInput.h"

#include "Log.h"

#include "virtual-keyboard-unstable-v1-client-protocol.h"
#include "wlr-virtual-pointer-unstable-v1-client-protocol.h"
#include "xdg-output-unstable-v1-client-protocol.h"

#include <QSocketNotifier>

#include <wayland-client.h>

#include <algorithm>
#include <cerrno>
#include <chrono>
#include <cmath>
#include <cstring>
#include <fcntl.h>
#include <sys/mman.h>
#include <unistd.h>

namespace gf::connect {

    namespace {
        constexpr uint32_t kMaxKeymap = 4 * 1024 * 1024;

        uint32_t now() {
            using namespace std::chrono;
            return uint32_t(duration_cast<milliseconds>(steady_clock::now().time_since_epoch()).count());
        }

        // A file without a name, readable by whom it is given to.
        int fileOf(const QByteArray& text) {
            const int fd = ::memfd_create("grassfield-keymap", MFD_CLOEXEC | MFD_ALLOW_SEALING);
            if (fd < 0)
                return -1;
            const qsizetype size = text.size() + 1; // with its final zero
            if (::write(fd, text.constData(), size_t(size)) != size) {
                ::close(fd);
                return -1;
            }
            ::fcntl(fd, F_ADD_SEALS, F_SEAL_SHRINK | F_SEAL_GROW | F_SEAL_WRITE | F_SEAL_SEAL);
            return fd;
        }
    }

    struct VirtualInput::Wire {
        struct Screen {
            wl_output*      output  = nullptr;
            zxdg_output_v1* logical = nullptr;
            QRect           place;
            Wire*           wire = nullptr;
        };

        VirtualInput*                                   owner    = nullptr;
        wl_display*                                     display  = nullptr;
        wl_registry*                                    registry = nullptr;
        wl_seat*                                        seat     = nullptr;
        wl_keyboard*                                    keyboard = nullptr;
        zwlr_virtual_pointer_manager_v1*                pointers = nullptr;
        zwp_virtual_keyboard_manager_v1*                keyboards = nullptr;
        zxdg_output_manager_v1*                         outputs  = nullptr;
        zwlr_virtual_pointer_v1*                        pointer  = nullptr;
        zwp_virtual_keyboard_v1*                        boards[2] = {};
        bool                                            typed[2]  = {}; // a keyboard has a layout
        QHash<uint32_t, std::shared_ptr<Screen>>        screens;

        void follow(Screen& screen) {
            if (!outputs || screen.logical)
                return;
            static const zxdg_output_v1_listener listener{
                .logical_position = [](void* data, zxdg_output_v1*, int32_t x, int32_t y) { static_cast<Screen*>(data)->place.moveTo(x, y); },
                .logical_size     = [](void* data, zxdg_output_v1*, int32_t width, int32_t height) { static_cast<Screen*>(data)->place.setSize({width, height}); },
                .done             = [](void* data, zxdg_output_v1*) { static_cast<Screen*>(data)->wire->owner->measure(); },
                .name             = [](void*, zxdg_output_v1*, const char*) {},
                .description      = [](void*, zxdg_output_v1*, const char*) {},
            };
            screen.logical = zxdg_output_manager_v1_get_xdg_output(outputs, screen.output);
            zxdg_output_v1_add_listener(screen.logical, &listener, &screen);
        }

        void found(uint32_t name, const char* interface, uint32_t version) {
            const auto is = [interface](const wl_interface& wanted) { return std::strcmp(interface, wanted.name) == 0; };
            if (is(wl_seat_interface) && !seat) {
                static const wl_seat_listener listener{
                    .capabilities =
                        [](void* data, wl_seat* seat, uint32_t can) {
                            auto* wire = static_cast<Wire*>(data);
                            if ((can & WL_SEAT_CAPABILITY_KEYBOARD) && !wire->keyboard) {
                                wire->keyboard = wl_seat_get_keyboard(seat);
                                wl_keyboard_add_listener(wire->keyboard, &keys, wire);
                            }
                        },
                    .name = [](void*, wl_seat*, const char*) {},
                };
                seat = static_cast<wl_seat*>(wl_registry_bind(registry, name, &wl_seat_interface, std::min(version, 5u)));
                wl_seat_add_listener(seat, &listener, this);
            } else if (is(zwlr_virtual_pointer_manager_v1_interface)) {
                pointers = static_cast<zwlr_virtual_pointer_manager_v1*>(wl_registry_bind(registry, name, &zwlr_virtual_pointer_manager_v1_interface, 1));
            } else if (is(zwp_virtual_keyboard_manager_v1_interface)) {
                keyboards = static_cast<zwp_virtual_keyboard_manager_v1*>(wl_registry_bind(registry, name, &zwp_virtual_keyboard_manager_v1_interface, 1));
            } else if (is(zxdg_output_manager_v1_interface)) {
                outputs = static_cast<zxdg_output_manager_v1*>(wl_registry_bind(registry, name, &zxdg_output_manager_v1_interface, std::min(version, 2u)));
                for (const auto& screen : std::as_const(screens))
                    follow(*screen);
            } else if (is(wl_output_interface)) {
                auto screen    = std::make_shared<Screen>();
                screen->wire   = this;
                screen->output = static_cast<wl_output*>(wl_registry_bind(registry, name, &wl_output_interface, 1));
                screens.insert(name, screen);
                follow(*screen);
            }
        }

        void gone(uint32_t name) {
            const auto screen = screens.take(name);
            if (!screen)
                return;
            if (screen->logical)
                zxdg_output_v1_destroy(screen->logical);
            wl_output_destroy(screen->output);
            owner->measure();
        }

        ~Wire() {
            for (const auto& screen : std::as_const(screens)) {
                if (screen->logical)
                    zxdg_output_v1_destroy(screen->logical);
                wl_output_destroy(screen->output);
            }
            for (zwp_virtual_keyboard_v1* board : boards) {
                if (board)
                    zwp_virtual_keyboard_v1_destroy(board);
            }
            if (pointer)
                zwlr_virtual_pointer_v1_destroy(pointer);
            if (display) {
                wl_display_flush(display);
                wl_display_disconnect(display);
            }
        }

        static const wl_keyboard_listener keys;
    };

    // Only the layout is wanted: this program has no window, so no key of the person ever comes here.
    const wl_keyboard_listener VirtualInput::Wire::keys{
        .keymap =
            [](void* data, wl_keyboard*, uint32_t format, int fd, uint32_t size) {
                auto* wire = static_cast<Wire*>(data);
                if (format == WL_KEYBOARD_KEYMAP_FORMAT_XKB_V1 && size > 1 && size <= kMaxKeymap) {
                    void* text = ::mmap(nullptr, size, PROT_READ, MAP_PRIVATE, fd, 0);
                    if (text != MAP_FAILED) {
                        const QByteArray keymap(static_cast<const char*>(text), qsizetype(::strnlen(static_cast<const char*>(text), size)));
                        ::munmap(text, size);
                        emit wire->owner->layoutChanged(keymap);
                    }
                }
                ::close(fd);
            },
        .enter       = [](void*, wl_keyboard*, uint32_t, wl_surface*, wl_array*) {},
        .leave       = [](void*, wl_keyboard*, uint32_t, wl_surface*) {},
        .key         = [](void*, wl_keyboard*, uint32_t, uint32_t, uint32_t, uint32_t) {},
        .modifiers   = [](void*, wl_keyboard*, uint32_t, uint32_t, uint32_t, uint32_t, uint32_t) {},
        .repeat_info = [](void*, wl_keyboard*, int32_t, int32_t) {},
    };

    VirtualInput::VirtualInput(QObject* parent) : QObject(parent) {}

    VirtualInput::~VirtualInput() { releaseAll(); }

    bool VirtualInput::open() {
        auto wire     = std::make_unique<Wire>();
        wire->owner   = this;
        wire->display = wl_display_connect(nullptr);
        if (!wire->display)
            return false;
        m_wire = std::move(wire);
        static const wl_registry_listener listener{
            .global        = [](void* data, wl_registry*, uint32_t name, const char* interface, uint32_t version) { static_cast<Wire*>(data)->found(name, interface, version); },
            .global_remove = [](void* data, wl_registry*, uint32_t name) { static_cast<Wire*>(data)->gone(name); },
        };
        m_wire->registry = wl_display_get_registry(m_wire->display);
        wl_registry_add_listener(m_wire->registry, &listener, m_wire.get());
        // What there is, then what each says of itself.
        if (wl_display_roundtrip(m_wire->display) < 0 || !m_wire->seat || !m_wire->pointers || !m_wire->keyboards) {
            m_wire.reset();
            return false;
        }
        m_wire->pointer = zwlr_virtual_pointer_manager_v1_create_virtual_pointer(m_wire->pointers, m_wire->seat);
        for (auto*& board : m_wire->boards)
            board = zwp_virtual_keyboard_manager_v1_create_virtual_keyboard(m_wire->keyboards, m_wire->seat);
        if (wl_display_roundtrip(m_wire->display) < 0 || wl_display_roundtrip(m_wire->display) < 0) {
            m_wire.reset();
            return false;
        }
        m_notifier = std::make_unique<QSocketNotifier>(wl_display_get_fd(m_wire->display), QSocketNotifier::Read);
        connect(m_notifier.get(), &QSocketNotifier::activated, this, &VirtualInput::read);
        measure();
        return true;
    }

    void VirtualInput::read() {
        if (wl_display_dispatch(m_wire->display) >= 0)
            return flush();
        m_broken = true;
        m_notifier->setEnabled(false);
        log(QStringLiteral("input: the compositor went away"));
        emit lost();
    }

    void VirtualInput::flush() {
        // A full buffer is written with the next one.
        if (!m_broken && wl_display_flush(m_wire->display) < 0 && errno != EAGAIN)
            m_broken = true;
    }

    void VirtualInput::measure() {
        QRect all;
        for (const auto& screen : std::as_const(m_wire->screens))
            all |= screen->place;
        if (all == m_screens)
            return;
        m_screens = all;
        emit screensChanged();
    }

    void VirtualInput::move(double dx, double dy) {
        if (m_wire && std::isfinite(dx) && std::isfinite(dy))
            zwlr_virtual_pointer_v1_motion(m_wire->pointer, now(), wl_fixed_from_double(std::clamp(dx, -10000.0, 10000.0)), wl_fixed_from_double(std::clamp(dy, -10000.0, 10000.0)));
    }

    void VirtualInput::moveTo(double x, double y) {
        if (!m_wire || m_screens.isEmpty() || !std::isfinite(x) || !std::isfinite(y))
            return;
        const auto within = [](double at, int from, int size) { return uint32_t(std::clamp(std::lround(at) - from, 0L, long(size) - 1)); };
        zwlr_virtual_pointer_v1_motion_absolute(m_wire->pointer, now(), within(x, m_screens.x(), m_screens.width()), within(y, m_screens.y(), m_screens.height()), uint32_t(m_screens.width()),
                                                uint32_t(m_screens.height()));
    }

    void VirtualInput::button(uint32_t code, bool down) {
        if (!m_wire || m_buttons.contains(code) == down)
            return;
        if (down)
            m_buttons.insert(code);
        else
            m_buttons.remove(code);
        zwlr_virtual_pointer_v1_button(m_wire->pointer, now(), code, down ? WL_POINTER_BUTTON_STATE_PRESSED : WL_POINTER_BUTTON_STATE_RELEASED);
    }

    void VirtualInput::scroll(double dx, double dy) {
        if (!m_wire || !std::isfinite(dx) || !std::isfinite(dy))
            return;
        // Whole notches are a wheel, that apps answer by lines; anything else is a finger, answered by pixels.
        const auto notches = [](double d) { return std::fmod(d, kNotch) == 0 && std::abs(d) <= 100 * kNotch; };
        const bool wheel   = notches(dx) && notches(dy);
        zwlr_virtual_pointer_v1_axis_source(m_wire->pointer, wheel ? WL_POINTER_AXIS_SOURCE_WHEEL : WL_POINTER_AXIS_SOURCE_CONTINUOUS);
        for (const auto& [axis, delta] : {std::pair(WL_POINTER_AXIS_HORIZONTAL_SCROLL, dx), std::pair(WL_POINTER_AXIS_VERTICAL_SCROLL, dy)}) {
            if (delta == 0)
                continue;
            const wl_fixed_t value = wl_fixed_from_double(std::clamp(delta, -10000.0, 10000.0));
            if (wheel)
                zwlr_virtual_pointer_v1_axis_discrete(m_wire->pointer, now(), axis, value, int32_t(delta / kNotch));
            else
                zwlr_virtual_pointer_v1_axis(m_wire->pointer, now(), axis, value);
        }
    }

    void VirtualInput::done() {
        if (!m_wire)
            return;
        zwlr_virtual_pointer_v1_frame(m_wire->pointer);
        flush();
    }

    void VirtualInput::releaseAll() {
        const QSet<uint32_t> held = m_buttons;
        for (const uint32_t code : held)
            button(code, false);
        done();
    }

    void VirtualInput::keymap(Board board, const QByteArray& text) {
        const int fd = m_wire ? fileOf(text) : -1;
        if (fd < 0)
            return;
        zwp_virtual_keyboard_v1_keymap(m_wire->boards[int(board)], WL_KEYBOARD_KEYMAP_FORMAT_XKB_V1, fd, uint32_t(text.size() + 1));
        m_wire->typed[int(board)] = true;
        flush();
        ::close(fd);
    }

    // The compositor ends the connection of a program that presses a key of a keyboard without a layout.
    void VirtualInput::key(Board board, uint32_t code, bool down) {
        if (m_wire && m_wire->typed[int(board)])
            zwp_virtual_keyboard_v1_key(m_wire->boards[int(board)], now(), code, down ? WL_KEYBOARD_KEY_STATE_PRESSED : WL_KEYBOARD_KEY_STATE_RELEASED);
    }

    void VirtualInput::modifiers(Board board, uint32_t depressed, uint32_t group) {
        if (m_wire && m_wire->typed[int(board)])
            zwp_virtual_keyboard_v1_modifiers(m_wire->boards[int(board)], depressed, 0, 0, group);
    }

} // namespace gf::connect
