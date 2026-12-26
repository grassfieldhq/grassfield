#pragma once
#include "systembus.h"

#include <QString>
#include <QVariantMap>

// Settings > Connect (ADR-0093; docs/specs/connect.md): Grassfield's own service on the session bus, org.grassfield.Connect1
// (bridges/connect), and never the engine behind it: what a paired device may do is that service's to decide and to write.
// Pure over a BusCaller, tested with a fake bus (tests/unit/settings/tst_connectbus.cpp).
namespace grassfield::settings {

//   connectState  {"running": false} while Connect is off (nobody owns the name: that is an answer, not a failure), else the
//                 service's own State with "running": true: {"version", "engine", "name", "addresses": [...], "devices": [...],
//                 "phones": [...]}
StateResult connectState(BusCaller &bus);

// The one call a dev session may send (systembus.h isReadOnlyCall): State. Every other one changes something.
bool isConnectReadCall(const QString &service, const QString &iface, const QString &member);

// The actions, on the session bus, none of which asks for a password:
//   connect.refresh                       Refresh: the devices nearby are asked to show themselves again
//   connect.pair {id}                     RequestPairing(id)
//   connect.answer {id, on}               AnswerPairing(id, on): the answer to a device that asks, or (off) one asked from here
//                                         that is called off
//   connect.unpair {id}                   Unpair(id)
//   connect.allow {id, permission, on}    SetPermission(id, permission, on)
//   connect.ring {id}                     Ring(id)
//   connect.address {address, on}         AddAddress(address) or RemoveAddress(address)
//   connect.calls {address, on}           SetCalls(address, on): the calls of a phone connected in Bluetooth
bool isConnectAction(const QVariantMap &op);
bool validConnectAction(const QVariantMap &op);
// One action; "" on success, else the written reason.
QString runConnectAction(BusCaller &bus, const QVariantMap &op);

} // namespace grassfield::settings
