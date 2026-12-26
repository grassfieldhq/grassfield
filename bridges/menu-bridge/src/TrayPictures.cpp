#include "TrayPictures.h"

#include "TrayWatcher.h"

#include <QDBusArgument>
#include <QDBusMessage>
#include <QDBusPendingCallWatcher>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>

#include <algorithm>
#include <utility>

namespace gf::menubridge::tray {

    namespace {
        const QString   kItemInterface = QStringLiteral("org.kde.StatusNotifierItem");
        constexpr int   kMaxText       = 512;

        // The pixels of an a(iiay) property that suit `side` best (Quickshell's rule: the smallest that is large enough, else the largest),
        // among those that hold; nullopt for none. `any`: the list has entries, whether they hold or not.
        std::optional<pictures::Pixels> best(const QVariant& value, bool* any) {
            *any = false;
            if (value.metaType() != QMetaType::fromType<QDBusArgument>())
                return std::nullopt;
            const auto argument = value.value<QDBusArgument>();
            if (argument.currentSignature() != QLatin1String("a(iiay)"))
                return std::nullopt;
            struct Candidate {
                int        width = 0, height = 0;
                QByteArray data;
            };
            QList<Candidate> found;
            argument.beginArray();
            while (!argument.atEnd() && found.size() < kMaxPixmaps) {
                Candidate c;
                argument.beginStructure();
                argument >> c.width >> c.height >> c.data;
                argument.endStructure();
                found.append(std::move(c));
            }
            argument.endArray();
            *any                         = !found.isEmpty();
            const int                       side = pictures::kTraySide;
            std::optional<pictures::Pixels> out;
            int                             width = 0, height = 0;
            for (const Candidate& c : std::as_const(found)) {
                const bool adequate = c.width >= side && c.height >= side;
                const bool had      = width >= side && height >= side;
                if (out && !(adequate ? !had || c.width < width || c.height < height : !had && c.width >= width && c.height >= height))
                    continue;
                if (auto pixels = pictures::fromTray(c.width, c.height, c.data)) {
                    out    = std::move(pixels);
                    width  = c.width;
                    height = c.height;
                }
            }
            return out;
        }

        QString text(const QVariantMap& properties, const char* name) {
            return properties.value(QLatin1String(name)).toString().left(kMaxText);
        }
    } // namespace

    Shown shown(const QVariantMap& properties) {
        Shown         s;
        bool          any  = false;
        const QString icon = text(properties, "IconName");
        s.id               = text(properties, "Id");
        s.directory        = text(properties, "IconThemePath");
        if (text(properties, "Status") == QLatin1String("NeedsAttention")) {
            s.drawn = text(properties, "AttentionIconName").isEmpty();
            if (s.drawn) {
                s.pixels = best(properties.value(QStringLiteral("AttentionIconPixmap")), &any);
                if (!any)
                    s.pixels = best(properties.value(QStringLiteral("IconPixmap")), &any);
                if (!s.pixels)
                    s.name = icon;
            }
            return s;
        }
        s.drawn = icon.isEmpty() || !text(properties, "OverlayIconName").isEmpty();
        if (!s.drawn)
            return s;
        // Named, with an overlay beside it: the name's icon, without the overlay (docs/specs/menubar.md).
        if (!icon.isEmpty()) {
            s.name = icon;
            return s;
        }
        s.pixels = best(properties.value(QStringLiteral("IconPixmap")), &any);
        if (s.pixels) {
            if (const auto overlay = best(properties.value(QStringLiteral("OverlayIconPixmap")), &any))
                s.pixels = pictures::over(*s.pixels, *overlay);
        }
        return s;
    }

    QByteArray trayMessage(const QList<Line>& items) {
        QJsonArray list;
        for (const Line& i : items)
            list.append(QJsonObject{{QStringLiteral("id"), i.id}, {QStringLiteral("picture"), i.picture}, {QStringLiteral("name"), i.name}, {QStringLiteral("path"), i.directory}});
        return QJsonDocument(QJsonObject{{QStringLiteral("type"), QStringLiteral("tray")}, {QStringLiteral("items"), list}}).toJson(QJsonDocument::Compact) + '\n';
    }

    TrayPictures::TrayPictures(const QDBusConnection& bus, pictures::Store* store, std::function<void(const QByteArray&)> send)
        : m_bus(bus), m_store(store), m_send(std::move(send)) {}

    void TrayPictures::setItems(const QStringList& items) {
        const QStringList before = m_order;
        m_order                  = items.first(std::min<qsizetype>(items.size(), kMaxItems));
        for (const QString& item : before) {
            if (m_order.contains(item))
                continue;
            subscribe(item, false);
            for (const QString& file : m_items.take(item).files)
                m_store->drop(file);
        }
        for (const QString& item : std::as_const(m_order)) {
            if (m_items.contains(item))
                continue;
            m_items.insert(item, {});
            subscribe(item, true);
            ask(item);
        }
        report();
    }

    void TrayPictures::subscribe(const QString& item, bool on) {
        const QString service = Items::serviceOf(item), path = item.sliced(service.size());
        for (const char* name : {"NewIcon", "NewAttentionIcon", "NewOverlayIcon", "NewStatus"}) {
            if (on)
                m_bus.connect(service, path, kItemInterface, QLatin1String(name), this, SLOT(onChanged(QDBusMessage)));
            else
                m_bus.disconnect(service, path, kItemInterface, QLatin1String(name), this, SLOT(onChanged(QDBusMessage)));
        }
    }

    // The signal carries the sender's unique name, and the item may be known by another one: every item at that path is asked (few).
    void TrayPictures::onChanged(const QDBusMessage& signal) {
        const QStringList items = m_order;
        for (const QString& item : items) {
            const QString service = Items::serviceOf(item);
            if (item.sliced(service.size()) == signal.path() && (!service.startsWith(QLatin1Char(':')) || service == signal.service()))
                ask(item);
        }
    }

    void TrayPictures::ask(const QString& item) {
        auto it = m_items.find(item);
        if (it == m_items.end())
            return;
        if (it->asking) {
            it->again = true;
            return;
        }
        it->asking            = true;
        const QString service = Items::serviceOf(item);
        QDBusMessage  call    = QDBusMessage::createMethodCall(service, item.sliced(service.size()), QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("GetAll"));
        call << kItemInterface;
        auto* w = new QDBusPendingCallWatcher(m_bus.asyncCall(call, kCallTimeoutMs), this);
        connect(w, &QDBusPendingCallWatcher::finished, this, [this, item](QDBusPendingCallWatcher* reply) {
            reply->deleteLater();
            const QDBusMessage m  = reply->reply();
            const bool         ok = m.type() == QDBusMessage::ReplyMessage && !m.arguments().isEmpty();
            if (ok)
                answered(item, qdbus_cast<QVariantMap>(m.arguments().at(0)));
            const auto asked = m_items.find(item);
            if (asked == m_items.end())
                return;
            // An application busy at its start answers later: it is asked again for as long as its item is there. Else "asking" for a
            // while longer: what changes meanwhile is read once.
            const int wait = ok ? kRefreshMs : std::min(kRetryMaxMs, kRetryMs << std::min(asked->failed, 5));
            asked->failed  = ok ? 0 : asked->failed + 1;
            asked->again   = asked->again || !ok;
            QTimer::singleShot(wait, this, [this, item] {
                const auto entry = m_items.find(item);
                if (entry == m_items.end())
                    return;
                entry->asking = false;
                if (std::exchange(entry->again, false))
                    ask(item);
            });
        });
    }

    void TrayPictures::answered(const QString& item, const QVariantMap& properties) {
        const auto it = m_items.find(item);
        if (it == m_items.end())
            return;
        it->known            = true;
        it->shown            = shown(properties);
        const QByteArray png = it->shown.pixels ? pictures::png(*it->shown.pixels) : QByteArray();
        it->shown.pixels.reset(); // written below; not kept twice
        if (png != it->png) {
            it->png            = png;
            const QString file = m_store->put(png);
            it->files.append(file); // "" for none: the item shows none now
            while (it->files.size() > kKeptOfItem)
                m_store->drop(it->files.takeFirst());
        }
        report();
    }

    QByteArray TrayPictures::line() const {
        QList<Line> items;
        for (const QString& item : m_order) {
            const Item& i = m_items[item];
            if (i.known && i.shown.drawn)
                items.append({i.shown.id, i.files.isEmpty() ? QString() : i.files.constLast(), i.shown.name, i.shown.directory});
        }
        return trayMessage(items);
    }

    void TrayPictures::report() {
        const QByteArray now = line();
        if (now == m_reported)
            return;
        m_reported = now;
        m_send(now);
    }

} // namespace gf::menubridge::tray
