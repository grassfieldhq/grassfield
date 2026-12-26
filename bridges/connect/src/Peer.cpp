#include "Peer.h"

#include "Device.h"

#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QRegularExpression>
#include <QUrl>

namespace gf::connect {

    namespace {
        const QString       kScheme = QStringLiteral("grassfield-connect:");
        const QStringList   kTypes{QStringLiteral("offer"), QStringLiteral("got"), QStringLiteral("ask"), QStringLiteral("session"), QStringLiteral("fetch"), QStringLiteral("no")};
        const QStringList   kKinds{QStringLiteral("app"), QStringLiteral("file"), QStringLiteral("folder"), QStringLiteral("url")};
        constexpr qsizetype kNameLength  = 64;
        constexpr qsizetype kTitleLength = 200;

        // A file's name as the engine writes it: no folder, and none of the names that are not one.
        bool isFileName(const QString& name) {
            return !name.isEmpty() && name.size() <= 255 && name != QLatin1String(".") && name != QLatin1String("..") && !name.contains(QLatin1Char('/'))
                && std::none_of(name.cbegin(), name.cend(), [](QChar c) { return c.category() == QChar::Other_Control; });
        }

        QJsonObject write(const Item& item) {
            QJsonObject out{{QStringLiteral("app"), item.app}, {QStringLiteral("name"), item.name}, {QStringLiteral("title"), item.title}, {QStringLiteral("kind"), kindName(item.kind)}};
            if (!item.home.isEmpty())
                out.insert(QStringLiteral("home"), item.home);
            if (item.kind == Item::Kind::File) {
                out.insert(QStringLiteral("file"), item.file);
                out.insert(QStringLiteral("size"), item.size);
                out.insert(QStringLiteral("modified"), item.modified);
                if (item.page > 0)
                    out.insert(QStringLiteral("page"), item.page);
            }
            if (item.kind == Item::Kind::Url)
                out.insert(QStringLiteral("url"), item.url);
            return out;
        }

        std::optional<Item> read(const QJsonObject& object) {
            const qsizetype kind = kKinds.indexOf(object.value(QStringLiteral("kind")).toString());
            Item            item;
            item.app   = object.value(QStringLiteral("app")).toString();
            item.name  = cleanText(object.value(QStringLiteral("name")).toString(), kNameLength);
            item.title = cleanText(object.value(QStringLiteral("title")).toString(), kTitleLength);
            if (kind < 0 || (!item.app.isEmpty() && !isAppId(item.app)))
                return std::nullopt;
            item.kind = Item::Kind(kind);
            item.home = object.value(QStringLiteral("home")).toString();
            if (!item.home.isEmpty() && !isHomePath(item.home))
                return std::nullopt;
            switch (item.kind) {
                case Item::Kind::App:
                    if (item.app.isEmpty())
                        return std::nullopt;
                    item.home.clear();
                    break;
                case Item::Kind::Folder:
                    if (item.home.isEmpty())
                        return std::nullopt;
                    break;
                case Item::Kind::File:
                    item.file     = object.value(QStringLiteral("file")).toString();
                    item.size     = object.value(QStringLiteral("size")).toInteger(-1);
                    item.modified = object.value(QStringLiteral("modified")).toInteger();
                    item.page     = std::clamp(object.value(QStringLiteral("page")).toInt(), 0, 99999);
                    if (!isFileName(item.file) || item.size < 0)
                        return std::nullopt;
                    break;
                case Item::Kind::Url:
                    item.home.clear();
                    item.url = webAddress(object.value(QStringLiteral("url")).toString());
                    if (item.url.isEmpty())
                        return std::nullopt;
                    break;
            }
            return item;
        }
    }

    QString kindName(Item::Kind kind) { return kKinds.at(int(kind)); }

    bool isAppId(const QString& text) {
        static const QRegularExpression form(QRegularExpression::anchoredPattern(QStringLiteral("[A-Za-z0-9_][A-Za-z0-9_.@+-]{0,127}")));
        return form.match(text).hasMatch();
    }

    bool isHomePath(const QString& path) {
        if (path == QLatin1String("."))
            return true;
        if (path.isEmpty() || path.size() > 2048 || path.contains(QChar(0)))
            return false;
        const QStringList parts = path.split(QLatin1Char('/'));
        return std::none_of(parts.cbegin(), parts.cend(), [](const QString& part) { return part.isEmpty() || part == QLatin1String(".") || part == QLatin1String(".."); });
    }

    QString webAddress(const QString& text) {
        if (text.size() > 4096)
            return {};
        const QUrl url(text, QUrl::StrictMode);
        const bool web = url.scheme() == QLatin1String("https") || url.scheme() == QLatin1String("http");
        return url.isValid() && web && !url.host().isEmpty() && url.userInfo().isEmpty() ? QString::fromLatin1(url.toEncoded()) : QString();
    }

    QList<Item> flat(const QList<ItemDesktop>& desktops) {
        QList<Item> out;
        for (const ItemDesktop& desktop : desktops)
            out += desktop.items;
        return out;
    }

    bool isPeerAddress(const QString& address) { return address.startsWith(kScheme); }

    QString peerAddress(const PeerMessage& message) {
        using Kind = PeerMessage::Kind;
        QJsonObject object{{QStringLiteral("type"), kTypes.at(int(message.kind))}, {QStringLiteral("id"), message.id}};
        if (message.kind == Kind::Offer || message.kind == Kind::Session) {
            QJsonArray desktops;
            for (const ItemDesktop& desktop : message.desktops) {
                QJsonArray items;
                for (const Item& item : desktop.items)
                    items.append(write(item));
                desktops.append(QJsonObject{{QStringLiteral("name"), desktop.name}, {QStringLiteral("items"), items}});
            }
            object.insert(QStringLiteral("desktops"), desktops);
        }
        if (message.index >= 0)
            object.insert(QStringLiteral("item"), message.index);
        if (message.kind == Kind::No)
            object.insert(QStringLiteral("why"), message.why);
        const QString address =
            kScheme + QString::fromLatin1(QJsonDocument(object).toJson(QJsonDocument::Compact).toBase64(QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals));
        return address.size() <= kMaxPeerLength ? address : QString();
    }

    std::optional<PeerMessage> peerMessage(const QString& address) {
        using Kind = PeerMessage::Kind;
        if (!isPeerAddress(address) || address.size() > kMaxPeerLength)
            return std::nullopt;
        const auto text = QByteArray::fromBase64Encoding(address.mid(kScheme.size()).toLatin1(),
                                                         QByteArray::Base64UrlEncoding | QByteArray::OmitTrailingEquals | QByteArray::AbortOnBase64DecodingErrors);
        if (!text)
            return std::nullopt;
        const QJsonObject object = QJsonDocument::fromJson(*text).object();
        const qsizetype   type   = kTypes.indexOf(object.value(QStringLiteral("type")).toString());
        static const QRegularExpression id(QRegularExpression::anchoredPattern(QStringLiteral("[0-9a-f]{16}")));
        PeerMessage                     message;
        message.id = object.value(QStringLiteral("id")).toString();
        if (type < 0 || !id.match(message.id).hasMatch())
            return std::nullopt;
        message.kind = Kind(type);
        switch (message.kind) {
            case Kind::Got:
            case Kind::Ask: break;
            case Kind::Fetch:
            case Kind::No:
                message.index = object.value(QStringLiteral("item")).toInt(-1);
                message.why   = object.value(QStringLiteral("why")).toString();
                if (message.index < -1 || message.index >= kMaxPeerItems || (message.kind == Kind::Fetch && message.index < 0))
                    return std::nullopt;
                if (!QStringList{QStringLiteral("closed"), QStringLiteral("busy"), QStringLiteral("gone")}.contains(message.why))
                    message.why = QStringLiteral("busy");
                break;
            case Kind::Offer:
            case Kind::Session: {
                const QJsonArray desktops = object.value(QStringLiteral("desktops")).toArray();
                qsizetype        items    = 0;
                if (desktops.size() > kMaxPeerDesktops)
                    return std::nullopt;
                for (const QJsonValue& value : desktops) {
                    ItemDesktop desktop;
                    desktop.name = cleanText(value.toObject().value(QStringLiteral("name")).toString(), kNameLength);
                    for (const QJsonValue& entry : value.toObject().value(QStringLiteral("items")).toArray()) {
                        // One that is not understood is refused with the whole: the numbers of the others would be wrong.
                        const auto item = read(entry.toObject());
                        if (!item || ++items > kMaxPeerItems)
                            return std::nullopt;
                        desktop.items.append(*item);
                    }
                    message.desktops.append(desktop);
                }
                if (message.kind == Kind::Offer && items != 1)
                    return std::nullopt;
                break;
            }
        }
        return message;
    }

} // namespace gf::connect
