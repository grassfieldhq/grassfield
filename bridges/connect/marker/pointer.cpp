// Tells which computers give the pointer back (ADR-0093, lot C6). The engine offers to share this computer's mouse and keyboard with any
// device that takes a pointer, phones included, and there it would stay: only a computer whose engine understands
// "kdeconnect.shareinputdevices.request" says when the pointer leaves its screen. This plugin sends that packet and nothing else, by its
// description: the engine lists it for those computers alone (Policy.h, kPointerPlugin). It has no code and is never created.

#include <QObject>
#include <QtPlugin>

class PointerMarker : public QObject {
    Q_OBJECT
    Q_PLUGIN_METADATA(IID "org.grassfield.Connect.PointerMarker" FILE "grassfield_pointer.json")
};

#include "pointer.moc"
