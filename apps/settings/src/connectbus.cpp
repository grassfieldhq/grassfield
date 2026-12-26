#include "connectbus.h"

#include <QCoreApplication>
#include <QJsonDocument>
#include <QJsonParseError>
#include <QRegularExpression>

namespace grassfield::settings {

namespace {
const QString kService = QStringLiteral("org.grassfield.Connect1");
const QString kPath = QStringLiteral("/org/grassfield/Connect1");
constexpr int kReadMs = 3000;
constexpr int kActMs = 30000;
// A few dozen devices of a few hundred bytes: more than this is not the service's answer.
constexpr qsizetype kMaxState = 256 * 1024;

bool isText(const QVariant &v, qsizetype most)
{
    static const QRegularExpression control(QStringLiteral("[\\x00-\\x1f\\x7f]"));
    const QString s = v.toString();
    return v.metaType() == QMetaType::fromType<QString>() && !s.isEmpty() && s.size() <= most && !control.match(s).hasMatch();
}

bool isId(const QVariant &v)
{
    static const QRegularExpression id(QRegularExpression::anchoredPattern(QStringLiteral("[A-Za-z0-9_-]{32,38}")));
    return isText(v, 38) && id.match(v.toString()).hasMatch();
}

bool isPhone(const QVariant &v)
{
    static const QRegularExpression address(QRegularExpression::anchoredPattern(QStringLiteral("([0-9A-F]{2}:){5}[0-9A-F]{2}")));
    return isText(v, 17) && address.match(v.toString()).hasMatch();
}

bool isSwitch(const QVariant &v)
{
    return v.metaType() == QMetaType::fromType<bool>();
}

QString reasonFor(const QString &error)
{
    if (error.contains(QLatin1String("Connect1.Error.Unknown")))
        return QCoreApplication::translate("SystemBus", "the device is no longer there");
    if (error.contains(QLatin1String("Connect1.Error.Invalid")))
        return QCoreApplication::translate("SystemBus", "this is not a host name or an IP address");
    if (error.contains(QLatin1String("Connect1.Error.Failed")))
        return QCoreApplication::translate("SystemBus", "KDE Connect did not complete it");
    return reasonOf(error);
}
} // namespace

bool isConnectReadCall(const QString &service, const QString &iface, const QString &member)
{
    return service == kService && iface == kService && member == QLatin1String("State");
}

StateResult connectState(BusCaller &bus)
{
    StateResult r;
    const BusReply reply = bus.call(kService, kPath, kService, QStringLiteral("State"), {}, kReadMs);
    if (!reply.ok) {
        r.ok = reply.error.contains(QLatin1String("ServiceUnknown")) || reply.error.contains(QLatin1String("NameHasNoOwner"));
        if (r.ok)
            r.json = QJsonObject{{QStringLiteral("running"), false}};
        else
            r.error = reasonOf(reply.error);
        return r;
    }
    const QString text = reply.args.value(0).toString();
    QJsonParseError parse;
    const QJsonDocument state = text.size() <= kMaxState ? QJsonDocument::fromJson(text.toUtf8(), &parse) : QJsonDocument();
    if (!state.isObject() || state.object().value(QStringLiteral("version")).toInt() != 1) {
        r.error = QCoreApplication::translate("SystemBus", "its answer could not be read");
        return r;
    }
    r.json = state.object();
    r.json.insert(QStringLiteral("running"), true);
    r.ok = true;
    return r;
}

bool isConnectAction(const QVariantMap &op)
{
    return op.value(QStringLiteral("op")).toString().startsWith(QLatin1String("connect."));
}

bool validConnectAction(const QVariantMap &op)
{
    const QString name = op.value(QStringLiteral("op")).toString();
    const QVariant id = op.value(QStringLiteral("id")), on = op.value(QStringLiteral("on"));
    if (name == QLatin1String("connect.refresh"))
        return op.size() == 1;
    if (name == QLatin1String("connect.pair") || name == QLatin1String("connect.unpair") || name == QLatin1String("connect.ring"))
        return op.size() == 2 && isId(id);
    if (name == QLatin1String("connect.answer"))
        return op.size() == 3 && isId(id) && isSwitch(on);
    if (name == QLatin1String("connect.allow")) {
        // Which permissions there are is the service's to say (Invalid for one it does not know).
        static const QRegularExpression word(QRegularExpression::anchoredPattern(QStringLiteral("[a-z]{1,24}")));
        const QVariant permission = op.value(QStringLiteral("permission"));
        return op.size() == 4 && isId(id) && isSwitch(on) && isText(permission, 24) && word.match(permission.toString()).hasMatch();
    }
    if (name == QLatin1String("connect.edge")) {
        static const QStringList edges{QStringLiteral("left"), QStringLiteral("right"), QStringLiteral("above"), QStringLiteral("below")};
        const QVariant edge = op.value(QStringLiteral("edge"));
        return op.size() == 3 && isId(id) && isText(edge, 5) && edges.contains(edge.toString());
    }
    if (name == QLatin1String("connect.address"))
        return op.size() == 3 && isSwitch(on) && isText(op.value(QStringLiteral("address")), 253);
    if (name == QLatin1String("connect.calls") || name == QLatin1String("connect.alerts") || name == QLatin1String("connect.texts"))
        return op.size() == 3 && isSwitch(on) && isPhone(op.value(QStringLiteral("address")));
    if (name == QLatin1String("connect.invite"))
        return op.size() == 2 && isSwitch(on);
    return false;
}

QString runConnectAction(BusCaller &bus, const QVariantMap &op)
{
    if (!validConnectAction(op))
        return QCoreApplication::translate("SystemBus", "invalid request");
    const QString name = op.value(QStringLiteral("op")).toString(), id = op.value(QStringLiteral("id")).toString();
    const bool on = op.value(QStringLiteral("on")).toBool();
    QString member = QStringLiteral("Refresh"); // i18n-ignore: a D-Bus method name
    QVariantList args;
    if (name == QLatin1String("connect.pair")) {
        member = QStringLiteral("RequestPairing"); // i18n-ignore: a D-Bus method name
        args = {id};
    } else if (name == QLatin1String("connect.answer")) {
        member = QStringLiteral("AnswerPairing"); // i18n-ignore: a D-Bus method name
        args = {id, on};
    } else if (name == QLatin1String("connect.unpair")) {
        member = QStringLiteral("Unpair"); // i18n-ignore: a D-Bus method name
        args = {id};
    } else if (name == QLatin1String("connect.allow")) {
        member = QStringLiteral("SetPermission"); // i18n-ignore: a D-Bus method name
        args = {id, op.value(QStringLiteral("permission")).toString(), on};
    } else if (name == QLatin1String("connect.ring")) {
        member = QStringLiteral("Ring"); // i18n-ignore: a D-Bus method name
        args = {id};
    } else if (name == QLatin1String("connect.edge")) {
        member = QStringLiteral("SetEdge"); // i18n-ignore: a D-Bus method name
        args = {id, op.value(QStringLiteral("edge")).toString()};
    } else if (name == QLatin1String("connect.address")) {
        member = on ? QStringLiteral("AddAddress") : QStringLiteral("RemoveAddress"); // i18n-ignore: D-Bus method names
        args = {op.value(QStringLiteral("address")).toString()};
    } else if (name == QLatin1String("connect.alerts")) {
        member = QStringLiteral("SetAlerts"); // i18n-ignore: a D-Bus method name
        args = {op.value(QStringLiteral("address")).toString(), on};
    } else if (name == QLatin1String("connect.texts")) {
        member = QStringLiteral("SetTexts"); // i18n-ignore: a D-Bus method name
        args = {op.value(QStringLiteral("address")).toString(), on};
    } else if (name == QLatin1String("connect.invite")) {
        member = QStringLiteral("InvitePhone"); // i18n-ignore: a D-Bus method name
        args = {on};
    } else if (name == QLatin1String("connect.calls")) {
        member = QStringLiteral("SetCalls"); // i18n-ignore: a D-Bus method name
        args = {op.value(QStringLiteral("address")).toString(), on};
    }
    const BusReply r = bus.call(kService, kPath, kService, member, args, kActMs);
    if (r.ok)
        return QString();
    const QString reason = reasonFor(r.error);
    return reason.isEmpty() ? QCoreApplication::translate("SystemBus", "failed") : reason;
}

} // namespace grassfield::settings
