// What the engine forgets to tell Qt (ADR-0093, lot C6): how to write a list of maps on D-Bus. KDE Connect 26.12.0 gives the portal the edge
// by which the pointer leaves this screen as such a list; Qt does not know the type, the call is never sent ("Marshalling failed:
// Unregistered type") and the pointer never leaves. Nothing here is called or changed: the type is made known once, when the engine starts.
// Loaded by grassfield-connect-engine, for the engine alone; harmless once KDE Connect does it itself.

#include <QCoreApplication>
#include <QDBusMetaType>
#include <QList>
#include <QVariantMap>

namespace {
    void tell() { qDBusRegisterMetaType<QList<QVariantMap>>(); }
}

Q_COREAPP_STARTUP_FUNCTION(tell)
