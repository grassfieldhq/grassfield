#include "launchoptions.h"

#include <QCoreApplication>

namespace terminal {

namespace {
struct Launch {
    Q_DECLARE_TR_FUNCTIONS(Launch)
};
} // namespace

bool validAppId(const QString &id)
{
    if (id.isEmpty() || id.size() > 255)
        return false;
    for (const QChar c : id) {
        const char16_t u = c.unicode();
        const bool ok = (u >= 'a' && u <= 'z') || (u >= 'A' && u <= 'Z') || (u >= '0' && u <= '9') || u == '.' || u == '_' || u == '-';
        if (!ok)
            return false;
    }
    return true;
}

LaunchOptions parseLaunchOptions(const QList<QByteArray> &arguments)
{
    LaunchOptions o;
    for (qsizetype i = 0; i < arguments.size(); ++i) {
        const QByteArray &a = arguments.at(i);
        if (a == "-e" || a == "--") {
            // The rest is the command, untouched: xdg-terminal-exec and every script that starts a terminal count on it.
            o.command = arguments.mid(i + 1);
            if (o.command.isEmpty() || o.command.constFirst().isEmpty()) {
                o.command.clear();
                o.error = Launch::tr("There is no command after “%1”.").arg(QString::fromUtf8(a));
            }
            return o;
        }
        // --name=value, or --name followed by its value.
        const auto value = [&](const char *name, QByteArray *out) {
            const QByteArray option(name);
            if (a.startsWith(option + '=')) {
                *out = a.mid(option.size() + 1);
                return true;
            }
            if (a != option)
                return false;
            if (i + 1 >= arguments.size())
                o.error = Launch::tr("“%1” needs a value.").arg(QString::fromLatin1(name));
            else
                *out = arguments.at(++i);
            return true;
        };
        QByteArray text;
        if (value("--working-directory", &o.workingDirectory)) {
        } else if (value("--app-id", &text)) {
            o.appId = QString::fromUtf8(text);
            if (o.error.isEmpty() && !validAppId(o.appId))
                o.error = Launch::tr("“%1” is not an application id.").arg(o.appId);
        } else if (value("--title", &text)) {
            o.title = QString::fromUtf8(text);
        } else if (a == "--hold") {
            o.hold = true;
        } else if (a == "--drop-down") {
            o.dropDown = true;
        } else if (a == "-h" || a == "--help") {
            o.help = true;
        } else if (a == "-v" || a == "--version") {
            o.version = true;
        } else {
            o.error = Launch::tr("“%1” is not an option of Terminal.").arg(QString::fromUtf8(a));
        }
        if (!o.error.isEmpty())
            return o;
    }
    return o;
}

QString launchHelp()
{
    return Launch::tr("Usage: %1 [options] [-e command [argument…]]").arg(QStringLiteral("grassfield-terminal")) + QStringLiteral("\n\n")
        + QStringLiteral("  --working-directory=DIR  ") + Launch::tr("Open in this folder.") + QLatin1Char('\n')
        + QStringLiteral("  --app-id=ID              ") + Launch::tr("The window’s application id.") + QLatin1Char('\n')
        + QStringLiteral("  --title=TITLE            ") + Launch::tr("The window’s title.") + QLatin1Char('\n')
        + QStringLiteral("  --hold                   ") + Launch::tr("Keep the window when the command ends.") + QLatin1Char('\n')
        + QStringLiteral("  --drop-down              ") + Launch::tr("Show or hide the drop-down terminal.") + QLatin1Char('\n')
        + QStringLiteral("  -e COMMAND [ARGUMENT…]   ") + Launch::tr("Run this command instead of the shell; everything after -e belongs to it.") + QLatin1Char('\n')
        + QStringLiteral("  -h, --help               ") + Launch::tr("Show this help.") + QLatin1Char('\n')
        + QStringLiteral("  -v, --version            ") + Launch::tr("Show the version.") + QLatin1Char('\n');
}

} // namespace terminal
