// A program on a pseudo-terminal of its own (ADR-0078 section 5): a new session, the terminal as its controlling one, every
// other descriptor closed at exec, signals at their defaults. Everything is prepared before fork(); between fork() and exec()
// only async-signal-safe calls run, because the interface and the renderer have threads of their own.
#pragma once

#include "shellcommand.h"

#include <QString>
#include <sys/types.h>

namespace terminal {

struct PtySize {
    int columns = 80;
    int rows = 24;
    int width = 0;  // in device pixels, for programs that draw images
    int height = 0;
};

struct PtyProcess {
    int master = -1;  // the terminal's side, non-blocking
    int process = -1; // a pidfd: readable when the program has ended
    int failure = -1; // holds an errno (int) when the program could not start; nothing otherwise
    int go = -1;      // when the program waits: it starts on the first byte, or after a second
    pid_t pid = -1;
    int error = 0;    // errno of a failure before the program could be tried (no pseudo-terminal, no process left)

    bool started() const { return pid > 0; }
};

// Starts `command` in `directory` (the home folder when it cannot be entered). `waits`: the program holds until letGo().
PtyProcess startOnPty(const ShellCommand &command, const QByteArray &directory, const PtySize &size, bool waits);

// Lets a waiting program start; harmless when it does not wait.
void letGo(PtyProcess &process);

void resizePty(int master, const PtySize &size);

// How the program ended; the process is gone from the table afterwards. `failure` is read and closed.
struct PtyEnd {
    int exitCode = 0; // 128 + the signal when one ended it
    int signal = 0;
    int startError = 0; // the program never ran: why
};
PtyEnd endOf(PtyProcess &process);

// The process group in the terminal's foreground, 0 when it cannot be told.
pid_t foregroundGroup(int master);
// The short name of a process ("vim"), empty when it is gone.
QString processName(pid_t pid);
// The folder a process is in, empty when it cannot be read.
QString processDirectory(pid_t pid);

} // namespace terminal
