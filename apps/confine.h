#pragma once

// A file received is not trusted (R-6.13.6): what reads its content for Files and Preview (LibreOffice, ADR-0085; ffprobe and QtPdf,
// ADR-0087) runs inside bubblewrap. What every one of these programs has in common is here: the namespaces, the list of kernel calls,
// the bounds of the process. Each caller adds what its program sees. The security review starts here.

#include <QByteArray>
#include <QStringList>

#include <array>

namespace grassfield::apps::confine {

// bubblewrap and its arguments up to what the program sees: no network, no user, no capability, an empty environment, the system's
// programs and libraries read only. `calls`: the descriptor of refusedCalls().
QStringList bubblewrap(int calls);

// The kernel calls refused (a classic BPF program for bubblewrap's --seccomp); "" on a processor no list is written for.
QByteArray refusedCalls();

// `bytes` as a descriptor to read, in memory; -1 when it can't be made.
int inMemory(const char *name, const QByteArray &bytes);

struct Bounds {
    quint64 dataBytes;  // of memory, for each process
    quint64 cpuSeconds; // for each process
};
// This process, about to become the command: its bounds, and no descriptor but its three standard ones and `keep` (-1: none).
// Async-signal-safe.
void caller(const Bounds &bounds, const std::array<int, 3> &keep);

} // namespace grassfield::apps::confine
