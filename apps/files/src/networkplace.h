#pragma once

#include <QString>
#include <QStringList>
#include <QUrl>

// Which network this computer is on, to know whether a name such as "nas" still leads to the same server (ADR-0093). A server of SMB, FTP
// or plain WebDAV does not prove who it is: on another network any computer can answer for its name. So a document of such a server goes back
// by itself only on the network it was opened on.
namespace NetworkPlace
{
// One connection of this computer.
struct Link {
    QString uuid; // of its profile in NetworkManager ("" for a system without it)
    QString type; // NetworkManager's: "802-11-wireless", "802-3-ethernet", "vpn", "wireguard", "gsm"…
    bool keyed = false; // a wireless network that proved it knows the key of the profile
    QString gateway; // its IPv4 address ("" when it has none)
    QString hardware; // the gateway's hardware address ("" when not known)
    QString visit; // this very stay on the network: it ends when the link goes down
};

// What stands for a connection in a record: a digest, so that the file says nothing of where the person was. "" when the network can't
// be told from another one. A wireless name alone tells nothing (anyone can give it): the key or the stay does, with the gateway.
QString mark(const Link &link);
// The marks of the connections in use now, "" for each one that can't be told. Blocking (D-Bus, bounded): not on the interface's thread.
QStringList here();
// Whether every connection in use now was in use then: one more could be the one that answers.
bool same(const QStringList &then, const QStringList &now);
// Whether a server of this address proves who it is (its host key, its certificate), or is no server of a network at all (a phone).
bool proved(const QUrl &url);
} // namespace NetworkPlace
