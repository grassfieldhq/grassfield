#include "NotifyWatch.h"

#include "Log.h"

#include <cstring>
#include <systemd/sd-bus.h>

namespace gf::menubridge::pictures {

    namespace {
        constexpr char    kInterface[]   = "org.freedesktop.Notifications";
        constexpr quint64 kCallTimeoutUs = 2'000'000;

        // One hint's value, (iiibiiay) in a variant. Leaves the message after the variant; false when it cannot be read any further.
        bool readPicture(sd_bus_message* m, std::optional<Pixels>* pixels) {
            const char* contents = nullptr;
            char        type     = 0;
            if (sd_bus_message_peek_type(m, &type, &contents) <= 0 || type != SD_BUS_TYPE_VARIANT || contents == nullptr)
                return false;
            if (std::strcmp(contents, "(iiibiiay)") != 0)
                return sd_bus_message_skip(m, "v") >= 0;
            int32_t     width = 0, height = 0, stride = 0, bits = 0, channels = 0;
            int         alpha = 0;
            const void* data  = nullptr;
            size_t      size  = 0;
            if (sd_bus_message_enter_container(m, SD_BUS_TYPE_VARIANT, "(iiibiiay)") <= 0 || sd_bus_message_enter_container(m, SD_BUS_TYPE_STRUCT, "iiibiiay") <= 0 ||
                sd_bus_message_read(m, "iiibii", &width, &height, &stride, &alpha, &bits, &channels) <= 0 || sd_bus_message_read_array(m, SD_BUS_TYPE_BYTE, &data, &size) < 0 ||
                sd_bus_message_exit_container(m) < 0 || sd_bus_message_exit_container(m) < 0)
                return false;
            *pixels = fromNotification(width, height, stride, alpha != 0, bits, channels, QByteArrayView(static_cast<const char*>(data), static_cast<qsizetype>(size)));
            return true;
        }
    } // namespace

    Attached attachedTo(sd_bus_message* m) {
        Attached                    out;
        int                         best    = 3;
        static constexpr const char* kNames[] = {"image-data", "image_data", "icon_data"};
        // The app's name, the id, the icon, the texts and the buttons are not read.
        if (!sd_bus_message_has_signature(m, "susssasa{sv}i") || sd_bus_message_skip(m, "susssas") < 0 || sd_bus_message_enter_container(m, SD_BUS_TYPE_ARRAY, "{sv}") <= 0)
            return out;
        while (sd_bus_message_enter_container(m, SD_BUS_TYPE_DICT_ENTRY, "sv") > 0) {
            const char* key = nullptr;
            if (sd_bus_message_read(m, "s", &key) <= 0)
                return out;
            int rank = 0;
            while (rank < 3 && std::strcmp(key, kNames[rank]) != 0)
                ++rank;
            if (rank < best) {
                best         = rank;
                out.attached = true;
                out.pixels.reset();
                if (!readPicture(m, &out.pixels))
                    return out;
            } else if (sd_bus_message_skip(m, "v") < 0)
                return out;
            if (sd_bus_message_exit_container(m) < 0)
                return out;
        }
        return out;
    }

    NotifyWatch::NotifyWatch(Picture picture) : m_picture(std::move(picture)) {
        m_retry.setSingleShot(true);
        m_retry.setInterval(kRetryMs);
        connect(&m_retry, &QTimer::timeout, this, [this] { open(); });
    }

    NotifyWatch::~NotifyWatch() {
        close();
    }

    void NotifyWatch::watch(const QString& owner) {
        if (owner == m_owner && (m_bus != nullptr || m_retry.isActive()))
            return;
        close();
        m_owner = owner;
        open();
    }

    void NotifyWatch::close() {
        m_retry.stop();
        m_readable.reset();
        m_pending.clear();
        if (m_bus != nullptr)
            m_bus = sd_bus_close_unref(m_bus);
    }

    void NotifyWatch::open() {
        if (m_owner.isEmpty() || m_bus != nullptr)
            return;
        const QByteArray notify  = QByteArray("type='method_call',member='Notify',interface='") + kInterface + "'";
        const QByteArray answers = "type='method_return',sender='" + m_owner.toLatin1() + "'";
        // The session bus of the bridge's own connection (QtDBus), here as a monitor's.
        const QByteArray address = qEnvironmentVariableIsSet("DBUS_SESSION_BUS_ADDRESS") ? qgetenv("DBUS_SESSION_BUS_ADDRESS") : "unix:path=" + qgetenv("XDG_RUNTIME_DIR") + "/bus";
        int              r       = sd_bus_new(&m_bus);
        if (r >= 0)
            r = sd_bus_set_address(m_bus, address.constData());
        if (r >= 0)
            r = sd_bus_set_monitor(m_bus, 1);
        if (r >= 0)
            r = sd_bus_set_bus_client(m_bus, 1);
        if (r >= 0)
            r = sd_bus_start(m_bus);
        sd_bus_message* call = nullptr;
        if (r >= 0)
            r = sd_bus_message_new_method_call(m_bus, &call, "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus.Monitoring", "BecomeMonitor");
        if (r >= 0)
            r = sd_bus_message_append(call, "asu", 2, notify.constData(), answers.constData(), 0);
        if (r >= 0)
            r = sd_bus_call(m_bus, call, kCallTimeoutUs, nullptr, nullptr);
        sd_bus_message_unref(call);
        if (r < 0) {
            log(QStringLiteral("the notifications' pictures cannot be read (%1): applications' icons are shown instead").arg(QString::fromLocal8Bit(std::strerror(-r))));
            close();
            m_retry.start();
            return;
        }
        m_readable = std::make_unique<QSocketNotifier>(sd_bus_get_fd(m_bus), QSocketNotifier::Read);
        connect(m_readable.get(), &QSocketNotifier::activated, this, [this] { process(); });
        // What came with the answer is already read from the socket.
        QTimer::singleShot(0, this, [this] { process(); });
    }

    void NotifyWatch::process() {
        while (m_bus != nullptr) {
            sd_bus_message* message = nullptr;
            const int       r       = sd_bus_process(m_bus, &message);
            if (message != nullptr) {
                handle(message);
                sd_bus_message_unref(message);
            }
            if (r < 0) {
                log(QStringLiteral("the notifications' pictures: the bus connection closed (%1)").arg(QString::fromLocal8Bit(std::strerror(-r))));
                close();
                m_retry.start();
                return;
            }
            if (r == 0)
                return;
        }
    }

    void NotifyWatch::handle(sd_bus_message* m) {
        uint8_t  type   = 0;
        uint64_t cookie = 0;
        if (sd_bus_message_get_type(m, &type) < 0)
            return;
        if (type == SD_BUS_MESSAGE_METHOD_CALL && sd_bus_message_is_method_call(m, kInterface, "Notify") > 0) {
            const char* sender = sd_bus_message_get_sender(m);
            if (sender == nullptr || sd_bus_message_get_cookie(m, &cookie) < 0)
                return;
            Attached picture = attachedTo(m);
            if (!picture.attached)
                return;
            if (m_pending.size() >= kMaxPending)
                m_pending.removeFirst();
            m_pending.append({QByteArray(sender), cookie, std::move(picture.pixels)});
            return;
        }
        const char* to = sd_bus_message_get_destination(m);
        if (type != SD_BUS_MESSAGE_METHOD_RETURN || to == nullptr || sd_bus_message_get_reply_cookie(m, &cookie) < 0)
            return;
        for (qsizetype i = 0; i < m_pending.size(); ++i) {
            if (m_pending.at(i).cookie != cookie || m_pending.at(i).sender != to)
                continue;
            const Pending pending = m_pending.takeAt(i);
            uint32_t      id      = 0;
            if (sd_bus_message_read(m, "u", &id) > 0 && id > 0)
                m_picture(id, pending.pixels);
            return;
        }
    }

} // namespace gf::menubridge::pictures
