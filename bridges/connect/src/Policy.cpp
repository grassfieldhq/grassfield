#include "Policy.h"

#include "Peer.h"

#include <algorithm>

namespace gf::connect {

    const QList<Permission>& permissions() {
        static const QList<Permission> list{
            {QStringLiteral("notifications"), true, {QStringLiteral("kdeconnect_notifications")}},
            {QStringLiteral("calls"), true, {QStringLiteral("kdeconnect_telephony")}},
            {QStringLiteral("files"), true, {QStringLiteral("kdeconnect_share")}},
            {QStringLiteral("clipboard"), false, {QStringLiteral("kdeconnect_clipboard")}, true},
            // What is open here, for a Grassfield computer that asks (lot C4): no plugin does it, grassfield-connect answers itself.
            {QStringLiteral("session"), false, {}, true, kPeerPlugin},
            {QStringLiteral("media"), true, {QStringLiteral("kdeconnect_mpriscontrol"), QStringLiteral("kdeconnect_mprisremote")}},
            {QStringLiteral("volume"), false, {QStringLiteral("kdeconnect_systemvolume")}},
            {QStringLiteral("mirror"), false, {QStringLiteral("kdeconnect_sendnotifications")}},
        };
        return list;
    }

    const Permission* permission(const QString& id) {
        const QList<Permission>& all   = permissions();
        const auto               found = std::find_if(all.cbegin(), all.cend(), [&id](const Permission& p) { return p.id == id; });
        return found == all.cend() ? nullptr : &*found;
    }

    const QStringList& alwaysOpen() {
        static const QStringList list{QStringLiteral("kdeconnect_battery"), QStringLiteral("kdeconnect_findmyphone")};
        return list;
    }

    const QStringList& reviewedClosed() {
        static const QStringList list{
            // Ours, without code: it is there to be listed (bridges/connect/marker), and loading it could only fail.
            kPeerPlugin,
            QStringLiteral("kdeconnect_connectivity_report"), QStringLiteral("kdeconnect_contacts"), QStringLiteral("kdeconnect_digitizer"),
            QStringLiteral("kdeconnect_findthisdevice"),    QStringLiteral("kdeconnect_lockdevice"),
            QStringLiteral("kdeconnect_mmtelephony"),       QStringLiteral("kdeconnect_mousepad"),
            QStringLiteral("kdeconnect_pausemusic"),        QStringLiteral("kdeconnect_ping"),
            QStringLiteral("kdeconnect_presenter"),         QStringLiteral("kdeconnect_remotecommands"),
            QStringLiteral("kdeconnect_remotecontrol"),     QStringLiteral("kdeconnect_remotekeyboard"),
            QStringLiteral("kdeconnect_remotesystemvolume"), QStringLiteral("kdeconnect_runcommand"),
            QStringLiteral("kdeconnect_screensaver_inhibit"), QStringLiteral("kdeconnect_sftp"),
            QStringLiteral("kdeconnect_shareinputdevices"), QStringLiteral("kdeconnect_shareinputdevicesremote"),
            QStringLiteral("kdeconnect_sms"),               QStringLiteral("kdeconnect_virtualmonitor"),
        };
        return list;
    }

    PluginStates policyFor(const PluginStates& recorded, const QStringList& installed) {
        PluginStates out;
        for (const QString& plugin : installed)
            out.insert(plugin, false);
        for (const QString& plugin : reviewedClosed())
            out.insert(plugin, false);
        for (const QString& plugin : alwaysOpen())
            out.insert(plugin, true);
        for (const Permission& p : permissions()) {
            for (const QString& plugin : p.plugins)
                out.insert(plugin, !p.kept && recorded.value(plugin, p.atPairing));
        }
        return out;
    }

    bool allowed(const PluginStates& states, const Permission& permission) {
        return std::all_of(permission.plugins.cbegin(), permission.plugins.cend(), [&states](const QString& p) { return states.value(p, false); });
    }

    QStringList usable(const QStringList& supportedPlugins) {
        QStringList out;
        for (const Permission& p : permissions()) {
            const QStringList wanted = p.needs.isEmpty() ? p.plugins : QStringList{p.needs};
            if (std::any_of(wanted.cbegin(), wanted.cend(), [&supportedPlugins](const QString& s) { return supportedPlugins.contains(s); }))
                out.append(p.id);
        }
        return out;
    }

} // namespace gf::connect
