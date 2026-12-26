// How an office document is read (ADR-0085): LibreOffice, inside bubblewrap, makes its pages into a PDF. Pure: what is run, with which
// settings and which list of kernel calls. officepreview.cpp runs it. A document received is not trusted (R-6.13.6): the security review
// starts here.
#pragma once

#include <QByteArray>
#include <QString>
#include <QStringList>

#include <optional>

namespace preview::office {

constexpr qint64 kMaxDocumentBytes = 64LL * 1024 * 1024;
constexpr qint64 kMaxPagesBytes = 64LL * 1024 * 1024; // of PDF
constexpr int kMaxPages = 50;
constexpr int kDeadlineMs = 20000;
constexpr qint64 kFolderBytes = 256LL * 1024 * 1024; // the only place it can write, in memory
constexpr quint64 kProcessDataBytes = 1ULL << 30;    // for each process
constexpr quint64 kProcessCpuSeconds = 20;
constexpr int kProcesses = 64;                       // in the sandbox: a document needs fewer than 16
constexpr qint64 kScopeMemoryBytes = 1536LL * 1024 * 1024; // for all of it, its folder included
constexpr int kScopeTasks = 96;

// How LibreOffice takes a type of document: the ending it knows it by, the filter that reads it (never one it would choose from the
// content, among some hundred old formats) and the one that writes its pages.
struct Format {
    QString suffix;
    QString reader;
    QString filter;
};
// The documents Glance has made into pages, by their type in shared-mime-info; nothing for any other.
std::optional<Format> formatOf(const QString &mimeType);
// The same, once its first bytes are known: nothing when they are not of that type (a damaged document; a .docx with a password, which is
// kept in another container). A .doc may be RTF, as old word processors wrote it.
constexpr qsizetype kStartBytes = 8;
std::optional<Format> formatOf(const QString &mimeType, const QByteArray &start);

// Descriptors the command gets (kept open for it, nothing else is).
struct Descriptors {
    int document = -1;
    int settings = -1;
    int calls = -1;
};
// The program and its arguments. `scope`: in a scope of the user's systemd, which bounds the memory of the whole. `fonts`: the folder of the
// user's own fonts. `language`: LANG, "" for none; anything that is not a locale's name is dropped.
QStringList command(const Format &format, const Descriptors &fds, bool scope, const QString &fonts, const QString &language);

// LibreOffice's settings for this one document (registrymodifications.xcu): nothing in it runs, nothing it links to is read.
QByteArray settings();

// The kernel calls refused (a classic BPF program for bubblewrap's --seccomp); "" on a processor no list is written for.
QByteArray refusedCalls();

// This process, about to become the command: its bounds, and no descriptor but its three standard ones and `fds`. Async-signal-safe.
void confineCaller(const Descriptors &fds);

} // namespace preview::office
