#pragma once

// The engine's own files (~/.config/kdeconnect), read and written while it is not running: the policy must hold from the first
// packet, and the engine connects to the devices it knows as soon as it starts.

#include "Policy.h"

namespace gf::connect {

    // The ids the protocol allows. Checked before one becomes part of a path, a D-Bus path or a line of the log.
    bool isDeviceId(const QString& id);

    class EngineConfig {
      public:
        // `configHome`: $XDG_CONFIG_HOME or ~/.config; `pluginDir`: where the engine's plugins are installed.
        EngineConfig(const QString& configHome, const QString& pluginDir);

        QStringList  pairedDevices() const;
        PluginStates recorded(const QString& id) const;

        // The plugins installed on this computer ("kdeconnect_battery"), so that one nobody reviewed is written closed.
        QStringList installedPlugins() const;

        // policyFor() of a device, written to its file; false when it cannot be written.
        bool applyPolicy(const QString& id) const;

        // The engine's own automatic sending of the clipboard, off: it would send a copied password (ADR-0093 D4). Read by its plugin
        // when it is loaded, so written before. False when it cannot be.
        bool quietClipboard(const QString& id) const;

        // The edge of the screens where the pointer goes to the device: "left", "right", "above", "below", or "" until one is chosen.
        QString pointerEdge(const QString& id) const;
        bool    setPointerEdge(const QString& id, const QString& edge) const;

      private:
        QString deviceFile(const QString& id) const;

        QString m_folder;
        QString m_pluginDir;
    };

} // namespace gf::connect
