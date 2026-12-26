// SPDX-License-Identifier: MIT
// grassfield-connect-input: one mouse and keyboard for several devices (ADR-0093 lot C6, docs/specs/connect.md CN-20). Run by
// grassfield-connect, never by the person, from the moment a device may use it.
//
// Usage: grassfield-connect-input receive | return
//   receive  another device may move the pointer and type here: the RemoteDesktop portal's backend, for the engine alone
//   return   this computer's mouse may go to another one: brings it back where Hyprland's portal does not (PointerReturn.h)
// Standard input of "receive", a word a line: "open" (it acts), "close" (it reads what comes and does nothing: the session is locked, or no device may),
// "release" (nothing stays pressed: a device left). It starts closed. The end of its input is the order to stop, for both.
// It says "ready" on its standard output once it can work.
// Exit status: 0 stopped, 1 the bus or the compositor went away, 2 it cannot work here (no bus, or a compositor that lets no program do it).

#include "InputServer.h"
#include "Log.h"
#include "PointerReturn.h"
#include "RemoteDesktop.h"
#include "Typist.h"
#include "VirtualInput.h"

#include <QCoreApplication>
#include <QDBusConnection>
#include <QSocketNotifier>

#include <cstdio>
#include <unistd.h>

using namespace gf::connect;

namespace {
    int refuse(const char* why) {
        log(QStringLiteral("input: ") + QLatin1String(why));
        return 2;
    }
}

int main(int argc, char** argv) {
    QCoreApplication app(argc, argv);
    QCoreApplication::setApplicationName(QStringLiteral("grassfield-connect-input"));
    const QString what = app.arguments().size() == 2 ? app.arguments().at(1) : QString();
    if (what != QLatin1String("receive") && what != QLatin1String("return")) {
        std::fprintf(stderr, "usage: grassfield-connect-input receive | return\n");
        return 2;
    }
    QDBusConnection bus = QDBusConnection::sessionBus();
    if (!bus.isConnected())
        return 2;
    const QString engine = QStringLiteral("org.kde.kdeconnect");

    VirtualInput input;
    Typist       typist(input);
    QObject::connect(&input, &VirtualInput::layoutChanged, &app, [&typist](const QByteArray& keymap) { typist.setLayout(keymap); });
    QObject::connect(&input, &VirtualInput::lost, &app, [] { QCoreApplication::exit(1); });
    InputServer   server(input, typist);
    RemoteDesktop portal(bus, engine, server, input, typist);
    PointerReturn back(engine);
    if (what == QLatin1String("return")) {
        if (!back.start())
            return refuse("the pointer would not come back by itself");
    } else {
        if (!input.open() || !portal.serve())
            return refuse("the pointer cannot be moved by another device here");
        if (!typist.hasLayout())
            typist.setDefaultLayout();
    }

    std::puts("ready");
    std::fflush(stdout);

    QSocketNotifier orders(STDIN_FILENO, QSocketNotifier::Read);
    QByteArray      line;
    QObject::connect(&orders, &QSocketNotifier::activated, &app, [&] {
        char          buffer[256];
        const ssize_t got = ::read(STDIN_FILENO, buffer, sizeof(buffer));
        if (got <= 0) {
            orders.setEnabled(false);
            return QCoreApplication::quit();
        }
        line.append(buffer, qsizetype(got));
        for (qsizetype end; (end = line.indexOf('\n')) >= 0; line.remove(0, end + 1)) {
            const QByteArray word = line.first(end);
            if (word == "open" || word == "close")
                server.setOpen(word == "open");
            else if (word == "release")
                server.releaseAll();
        }
        line.truncate(sizeof(buffer));
    });
    bus.connect(QString(), QStringLiteral("/org/freedesktop/DBus/Local"), QStringLiteral("org.freedesktop.DBus.Local"), QStringLiteral("Disconnected"), &app, SLOT(quit()));
    return QCoreApplication::exec();
}
