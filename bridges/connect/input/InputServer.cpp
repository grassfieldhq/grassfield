#include "InputServer.h"

#include "Log.h"

#include <QSocketNotifier>

#include <libeis.h>

#include <algorithm>
#include <sys/mman.h>
#include <unistd.h>

namespace gf::connect {

    InputServer::InputServer(VirtualInput& input, Typist& typist, QObject* parent) : QObject(parent), m_input(input), m_typist(typist) {
        m_eis = eis_new(nullptr);
        // Said by us, or not at all: its own lines name each event.
        eis_log_set_priority(m_eis, EIS_LOG_PRIORITY_ERROR);
        if (eis_setup_backend_fd(m_eis) != 0) {
            m_eis = eis_unref(m_eis);
            return;
        }
        m_notifier = new QSocketNotifier(eis_get_fd(m_eis), QSocketNotifier::Read, this);
        connect(m_notifier, &QSocketNotifier::activated, this, &InputServer::read);
        connect(&m_input, &VirtualInput::screensChanged, this, [this] {
            for (Client& client : m_clients) {
                if (client.seat)
                    offerAbsolute(client);
            }
        });
    }

    InputServer::~InputServer() {
        while (!m_clients.isEmpty())
            drop(m_clients.first().client);
        if (m_eis)
            eis_unref(m_eis);
    }

    int InputServer::connectClient() { return m_eis ? eis_backend_fd_add_client(m_eis) : -1; }

    InputServer::Client* InputServer::of(eis_client* client) {
        const auto found = std::find_if(m_clients.begin(), m_clients.end(), [client](const Client& c) { return c.client == client; });
        return found == m_clients.end() ? nullptr : &*found;
    }

    void InputServer::read() {
        eis_dispatch(m_eis);
        while (eis_event* event = eis_get_event(m_eis)) {
            take(event);
            eis_event_unref(event);
        }
    }

    void InputServer::take(eis_event* event) {
        eis_client* client = eis_event_get_client(event);
        switch (eis_event_get_type(event)) {
            case EIS_EVENT_CLIENT_CONNECT: {
                if (!eis_client_is_sender(client))
                    return eis_client_disconnect(client);
                Client one;
                one.client = eis_client_ref(client);
                eis_client_connect(client);
                one.seat = eis_client_new_seat(client, "grassfield");
                for (const auto what : {EIS_DEVICE_CAP_POINTER, EIS_DEVICE_CAP_POINTER_ABSOLUTE, EIS_DEVICE_CAP_BUTTON, EIS_DEVICE_CAP_SCROLL, EIS_DEVICE_CAP_KEYBOARD, EIS_DEVICE_CAP_TEXT})
                    eis_seat_configure_capability(one.seat, what);
                eis_seat_add(one.seat);
                m_clients.append(one);
                break;
            }
            case EIS_EVENT_CLIENT_DISCONNECT:
                drop(client);
                releaseAll();
                break;
            case EIS_EVENT_SEAT_BIND:
                if (Client* one = of(client); one && !one->pointer)
                    offer(*one);
                break;
            case EIS_EVENT_DEVICE_CLOSED: eis_device_remove(eis_event_get_device(event)); break;
            default:
                if (m_open)
                    act(event);
        }
    }

    void InputServer::act(eis_event* event) {
        switch (eis_event_get_type(event)) {
            case EIS_EVENT_POINTER_MOTION: m_input.move(eis_event_pointer_get_dx(event), eis_event_pointer_get_dy(event)); break;
            case EIS_EVENT_POINTER_MOTION_ABSOLUTE:
                // The engine speaks of the screens as windows see them; the region of the device starts at their corner.
                m_input.moveTo(eis_event_pointer_get_absolute_x(event), eis_event_pointer_get_absolute_y(event));
                break;
            case EIS_EVENT_BUTTON_BUTTON: m_input.button(eis_event_button_get_button(event), eis_event_button_get_is_press(event)); break;
            case EIS_EVENT_SCROLL_DELTA: m_input.scroll(eis_event_scroll_get_dx(event), eis_event_scroll_get_dy(event)); break;
            case EIS_EVENT_SCROLL_DISCRETE:
                // 120 is a notch there.
                m_input.scroll(eis_event_scroll_get_discrete_dx(event) * VirtualInput::kNotch / 120, eis_event_scroll_get_discrete_dy(event) * VirtualInput::kNotch / 120);
                break;
            case EIS_EVENT_KEYBOARD_KEY: m_typist.key(eis_event_keyboard_get_key(event), eis_event_keyboard_get_key_is_press(event)); break;
            case EIS_EVENT_TEXT_UTF8: m_typist.text(QString::fromUtf8(eis_event_text_get_utf8(event))); break;
            case EIS_EVENT_FRAME: m_input.done(); break;
            default: break;
        }
    }

    void InputServer::offer(Client& client) {
        const auto make = [&client](const char* name, std::initializer_list<eis_device_capability> can) {
            eis_device* device = eis_seat_new_device(client.seat);
            eis_device_configure_name(device, name);
            for (const auto what : can)
                eis_device_configure_capability(device, what);
            return device;
        };
        const auto give = [](eis_device* device) {
            eis_device_add(device);
            eis_device_resume(device);
        };
        client.pointer = make("grassfield pointer", {EIS_DEVICE_CAP_POINTER, EIS_DEVICE_CAP_BUTTON, EIS_DEVICE_CAP_SCROLL});
        give(client.pointer);
        client.writer = make("grassfield text", {EIS_DEVICE_CAP_TEXT});
        give(client.writer);
        offerAbsolute(client);

        const QByteArray text = enginesKeymap();
        const int        fd   = ::memfd_create("grassfield-keymap", MFD_CLOEXEC);
        client.keyboard       = make("grassfield keyboard", {EIS_DEVICE_CAP_KEYBOARD});
        if (fd >= 0 && ::write(fd, text.constData(), size_t(text.size()) + 1) == text.size() + 1) {
            if (eis_keymap* keymap = eis_device_new_keymap(client.keyboard, EIS_KEYMAP_TYPE_XKB, fd, size_t(text.size()) + 1)) {
                eis_keymap_add(keymap);
                eis_keymap_unref(keymap);
            }
        }
        if (fd >= 0)
            ::close(fd);
        give(client.keyboard);
    }

    void InputServer::offerAbsolute(Client& client) {
        if (client.absolute) {
            eis_device_remove(client.absolute);
            client.absolute = eis_device_unref(client.absolute);
        }
        const QRect screens = m_input.screens();
        // A place left of the first screen or above it cannot be said in this protocol: the pointer then stays where it is.
        if (screens.isEmpty() || screens.right() < 0 || screens.bottom() < 0)
            return;
        client.absolute = eis_seat_new_device(client.seat);
        eis_device_configure_name(client.absolute, "grassfield place");
        for (const auto what : {EIS_DEVICE_CAP_POINTER_ABSOLUTE, EIS_DEVICE_CAP_BUTTON, EIS_DEVICE_CAP_SCROLL})
            eis_device_configure_capability(client.absolute, what);
        eis_region* region = eis_device_new_region(client.absolute);
        eis_region_set_offset(region, uint32_t(std::max(0, screens.x())), uint32_t(std::max(0, screens.y())));
        eis_region_set_size(region, uint32_t(screens.right() + 1 - std::max(0, screens.x())), uint32_t(screens.bottom() + 1 - std::max(0, screens.y())));
        eis_region_add(region);
        eis_region_unref(region);
        eis_device_add(client.absolute);
        eis_device_resume(client.absolute);
    }

    void InputServer::drop(eis_client* client) {
        Client* one = of(client);
        if (!one)
            return;
        const Client gone = *one;
        m_clients.removeIf([client](const Client& c) { return c.client == client; });
        for (eis_device* device : {gone.pointer, gone.absolute, gone.keyboard, gone.writer}) {
            if (device)
                eis_device_unref(device);
        }
        eis_seat_unref(gone.seat);
        eis_client_unref(gone.client);
    }

    void InputServer::setOpen(bool open) {
        if (open == m_open)
            return;
        m_open = open;
        releaseAll();
    }

    void InputServer::releaseAll() {
        m_typist.releaseAll();
        m_input.releaseAll();
    }

} // namespace gf::connect
