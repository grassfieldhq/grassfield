// Addresses in what a program prints (docs/specs/terminal.md TM16, TM24): where they are in a line of text, and what may be done with
// one. A line comes from anyone (a remote computer, a downloaded file): nothing here opens anything.
#pragma once

#include <QString>
#include <QUrl>

namespace terminal {

struct FoundLink {
    qsizetype from = 0, length = 0;
    QString address;
    bool isNull() const { return length == 0; }
};

// The address that covers the character `at` of a line: http, https, mailto, file, ftp, ssh, git, gemini. A bracket or a full stop
// that belongs to the sentence round it is left out.
FoundLink linkAt(const QString &line, qsizetype at);

enum class LinkUse { Open, Show, Copy }; // in the browser or the mail app; in Files; nothing but copied
LinkUse linkUse(const QString &address);
// The address as it may be shown to a person: its real host first and in ASCII when it mixes scripts, no control or direction
// characters.
QString linkText(const QString &address);

} // namespace terminal
