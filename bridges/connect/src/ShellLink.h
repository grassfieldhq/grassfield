#pragma once

// The socket to the shell, connect/1 (docs/specs/connect.md): $XDG_RUNTIME_DIR/grassfield/connect.sock, one JSON object a line, one
// shell at a time. A file beside it, connect-ready, tells a waiting shell that it can connect: Connect is off for most people, and
// the shell must not try again and again. What the shell sends is checked here (the socket is a trust boundary, as the bridge's).

#include "Sessions.h"

#include <QByteArray>
#include <QJsonObject>
#include <QLocalServer>
#include <QLocalSocket>
#include <QObject>
#include <QPointer>

#include <optional>

namespace gf::connect {

    struct ShellRequest {
        enum class Kind { Hello, Lock, Changed, Copied, Ring, SendClipboard, ChooseFiles, SendFiles, Action, Continue, Page, AskSession, Take, Windows, People, Call, Contacts, Write };
        Kind        kind   = Kind::Hello;
        int         seq    = 0;     // answered with the same number; 0: no answer wanted
        bool        locked = true;  // Lock
        bool        authorizing = false; // Lock: a password is asked for
        qint64      pid    = 0;     // Copied: the process the copy came from, 0 unknown
        QString     device;         // Ring, SendClipboard, ChooseFiles, SendFiles, Continue, Page, AskSession, Take; Write: or a Bluetooth address
        QString     id;             // Action: the activity; Take: the session; Windows: the question
        QString     action;         // Action: its button
        OpenWindow         window;   // Continue
        QString            url;      // Page: http or https, "" when it is no address to send
        QString            phone;    // Call: its Bluetooth address
        QString            words;    // People, Contacts: what was typed; Call, Write: the number
        QString            text;     // Write: the message
        QList<OpenDesktop> desktops; // Windows
        QList<int>         items;    // Take
        QStringList        paths;    // SendFiles
    };
    // One line of the shell; nullopt when it is not one of these, whole.
    std::optional<ShellRequest> shellRequest(const QByteArray& line);

    class ShellLink : public QObject {
        Q_OBJECT

      public:
        explicit ShellLink(const QString& path, QObject* parent = nullptr);
        ~ShellLink() override;

        // "" when it listens, else why not.
        QString listen();
        bool    connected() const { return !m_shell.isNull(); }
        void    send(const QJsonObject& line);

        // The windows of a whole session, with their titles.
        static constexpr int kMaxLine     = 256 * 1024;
        static constexpr int kMaxBadLines = 32;
        // The files the menu bar's capsule holds (shell/services/HeldFiles.qml).
        static constexpr int kMaxFiles = 64;

      signals:
        void requested(const gf::connect::ShellRequest& request);
        void left();

      private:
        void arrived();
        void read();

        QString                m_path;
        QLocalServer           m_server;
        QPointer<QLocalSocket> m_shell;
        QByteArray             m_buffer;
        int                    m_bad = 0;
    };

} // namespace gf::connect
