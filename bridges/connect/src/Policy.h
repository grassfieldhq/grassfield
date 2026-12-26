#pragma once

// What a paired device may do (ADR-0093 D3, cahier R-6.14.4): the engine opens nearly everything to a paired device, so
// Grassfield writes its own choice before a device is paired and again at each start. Pure: no bus, no file.

#include <QMap>
#include <QString>
#include <QStringList>

namespace gf::connect {

    // The engine's plugins as it names them ("kdeconnect_battery") with their state; a plugin the map does not hold was
    // never written, and the engine would then open it.
    using PluginStates = QMap<QString, bool>;

    // One switch of Settings > Connect > a device: its id and what it is at pairing.
    struct Permission {
        QString     id;
        bool        atPairing;
        QStringList plugins;
    };

    // The permissions of lot C1, in the order the pane shows them: notifications, files, media, volume, mirror.
    const QList<Permission>& permissions();
    const Permission*        permission(const QString& id);

    // Open for every paired device, without a switch: its battery, and making it ring.
    const QStringList& alwaysOpen();

    // Reviewed and kept closed: no switch yet, and one opened elsewhere is closed again (the clipboard waits for lot C2 and its
    // password filters, calls for lot C3; the pointer, the keyboard, the commands and the lock act on this computer).
    const QStringList& reviewedClosed();

    // The state to write for every plugin of `installed` and every one named above: a permission keeps what was recorded and
    // takes its value at pairing otherwise; everything else is closed, a plugin nobody reviewed included.
    PluginStates policyFor(const PluginStates& recorded, const QStringList& installed);

    // On when all of a permission's plugins are.
    bool allowed(const PluginStates& states, const Permission& permission);

    // The permissions a device can use at all, from the plugins the engine says it supports.
    QStringList usable(const QStringList& supportedPlugins);

} // namespace gf::connect
