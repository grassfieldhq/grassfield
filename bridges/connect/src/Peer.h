#pragma once

// What two Grassfield computers say to each other (docs/specs/connect.md, "Between two Grassfield computers"; ADR-0093 lot C4). The
// engine carries files and links only; a link that is not a web address it hands on without opening it. So a message is one:
// "grassfield-connect:" and the message as JSON, in base64url. It travels inside the engine's own encrypted link, between paired
// devices, and leaves no file. Everything is read here and nowhere else: what another computer sends is checked, cut and cleaned.
// Pure: no bus, no file.

#include <QList>
#include <QString>

#include <optional>

namespace gf::connect {

    // What a window shows, as one computer tells another: an app, and the document, folder or page in it when the app says it.
    struct Item {
        enum class Kind { App, File, Folder, Url };
        QString app;   // its desktop file's name, without ".desktop"
        QString name;  // the app's name there, for when it is not installed here
        QString title; // the document's or the window's
        Kind    kind = Kind::App;
        QString home;         // File, Folder: its path in the home folder ("" for a file outside of it; "." is the home folder)
        QString file;         // File: its name
        qint64  size     = 0; // File, bytes
        qint64  modified = 0; // File, ms since 1970
        QString url;          // Url: http or https
        int     page = 0;     // File: the page shown, from 1; 0 unknown

        bool operator==(const Item&) const = default;
    };
    QString kindName(Item::Kind kind);

    struct ItemDesktop {
        QString     name; // "" when the person gave it none
        QList<Item> items;

        bool operator==(const ItemDesktop&) const = default;
    };

    struct PeerMessage {
        enum class Kind {
            Offer,   // "continue this here": one item
            Got,     // an offer was shown
            Ask,     // "what is open there?"
            Session, // the answer: the desktops
            Fetch,   // "send me the document of item `index`"
            No,      // an ask or a fetch that is not done, and why: "closed" (not allowed), "busy" (cannot say now), "gone" (no such document)
        };
        Kind               kind = Kind::Got;
        QString            id;         // the offer, the ask or the session it is about, 16 hexadecimal digits, chosen by the sender of the first
        QList<ItemDesktop> desktops;   // Offer: one of one item; Session
        int                index = -1; // Fetch, and No to a fetch: the item, counted through all the desktops
        QString            why;        // No
    };

    inline constexpr int       kMaxPeerDesktops = 32;
    inline constexpr int       kMaxPeerItems    = 200;
    inline constexpr qsizetype kMaxPeerLength   = 512 * 1024;

    // The capability by which Grassfield computers know each other, as the engine lists it among a device's plugins (bridges/connect/marker).
    inline const QString kPeerPlugin = QStringLiteral("grassfield_connect");

    bool isPeerAddress(const QString& address);
    // "" when it is longer than the other side takes.
    QString                    peerAddress(const PeerMessage& message);
    std::optional<PeerMessage> peerMessage(const QString& address);

    // The items of all the desktops, in order: what `index` counts.
    QList<Item> flat(const QList<ItemDesktop>& desktops);

    // An http or https address with a host and no password, "" otherwise.
    QString webAddress(const QString& text);
    bool    isAppId(const QString& text);
    // A path that stays in the home folder it is relative to: "Documents/a.pdf"; not "/etc", "../x" or "a//b".
    bool    isHomePath(const QString& path);

} // namespace gf::connect
