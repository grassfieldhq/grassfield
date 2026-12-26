// Tells other computers that Grassfield Connect runs here (ADR-0093, lot C4). The engine announces to every device what its plugins
// understand, and lists for a device the plugins both sides have: this file adds one name to both, "grassfield.connect.1", and
// nothing else. It has no code that the engine calls: it is read for its description, written closed (Policy.cpp) and never created.
// It lies in a folder of ours that only our start of the engine names (packaging/connect/grassfield-connect-engine).

#include <QObject>
#include <QtPlugin>

class Marker : public QObject {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID "org.grassfield.Connect.Marker" FILE "grassfield_connect.json")
};

#include "connect.moc"
