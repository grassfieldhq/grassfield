// One pane's program: its pseudo-terminal, the engine's terminal (libghostty-vt) and what the interface may know of both. No
// drawing and no window here: TerminalView draws a session, the QML tabs hold them, and a session outlives the item that shows
// it (a pane moved to another window, a hidden drop-down terminal).
//
// Threads: a reader thread per session waits for output and parses it under the session's lock; the interface takes the same
// lock (Hold) to read a frame, scroll, select or encode a key. What the program asks for in the middle of parsing (a title, a
// bell, a notification, the clipboard) is only noted there; take() hands it to the interface once, whatever the pace of the
// output, so a program cannot flood the interface with events.
#pragma once

#include "pty.h"
#include "shellcommand.h"

#include <QByteArray>
#include <QColor>
#include <QElapsedTimer>
#include <QList>
#include <QMutex>
#include <QObject>
#include <QRecursiveMutex>
#include <QString>
#include <QStringList>
#include <QTimer>
#include <atomic>
#include <functional>
#include <ghostty/vt.h>
#include <memory>

class QThread;

namespace terminal {

struct SessionColors {
    QColor foreground, background, cursor;
    QList<QColor> ansi; // the sixteen; the other 240 are the standard cube and greys, or a theme's own when it gives 256
    bool dark = true;
};

// A stretch of one visible row: cells from..to, both included.
struct RowSpan {
    int row = 0;
    int from = 0;
    int to = 0;
    bool current = false;
    bool operator==(const RowSpan &o) const { return row == o.row && from == o.from && to == o.to && current == o.current; }
};

class Session : public QObject
{
    Q_OBJECT
    // What the pane is called: what the program calls itself, else the command that runs, else the folder.
    Q_PROPERTY(QString title READ title NOTIFY titleChanged)
    Q_PROPERTY(QString directory READ directory NOTIFY titleChanged) // an absolute path of this computer, or empty
    Q_PROPERTY(QString command READ command NOTIFY titleChanged)     // the command that runs, empty at a prompt
    Q_PROPERTY(bool marked READ marked NOTIFY titleChanged)          // the shell marks its prompts and commands
    Q_PROPERTY(int progressState READ progressState NOTIFY progressChanged) // 0 none, 1 value, 2 error, 3 unknown, 4 paused
    Q_PROPERTY(int progress READ progress NOTIFY progressChanged)           // 0 to 100, -1 without a value
    Q_PROPERTY(bool running READ running NOTIFY runningChanged)
    Q_PROPERTY(bool startFailed READ startFailed NOTIFY runningChanged)
    Q_PROPERTY(QString endText READ endText NOTIFY runningChanged) // why it ended, in words; empty while it runs
    Q_PROPERTY(bool lingers READ lingers NOTIFY runningChanged)    // it ended and its text stays until a key closes it
    Q_PROPERTY(int bells READ bells NOTIFY bellsChanged)           // rung and not looked at yet
    // What the interface keeps with the pane, since its view may be made again: it is in view in the window with the keyboard;
    // its own text size, in steps over the settings'.
    Q_PROPERTY(bool seen READ seen WRITE setSeen NOTIFY seenChanged)
    Q_PROPERTY(int textSteps READ textSteps WRITE setTextSteps NOTIFY textStepsChanged)
    Q_PROPERTY(int matchCount READ matchCount NOTIFY matchesChanged)
    Q_PROPERTY(int matchIndex READ matchIndex NOTIFY matchesChanged) // 0 is the most recent; -1 for none
    Q_PROPERTY(bool searching READ searching NOTIFY matchesChanged)
    Q_PROPERTY(bool hasSelection READ hasSelection NOTIFY selectionChanged)

public:
    // What to run. `command` empty: the person's shell.
    struct Request {
        QList<QByteArray> command;
        QByteArray directory;
        Environment environment;
        QByteArray integration; // the folder of the shell scripts, empty for none
        bool hold = false;
        // Moves a new process somewhere before it starts (its own scope); null starts it at once.
        std::function<void(pid_t, std::function<void()>)> adopt;
    };

    explicit Session(const Request &request, QObject *parent = nullptr);
    ~Session() override;

    // --- the program
    void start(); // resize() starts it once the size is known; a session that already runs is left alone
    Q_INVOKABLE void restart();
    // Any thread. A `reply` the program asked for is dropped when it does not read them; what a person types never is.
    void write(const QByteArray &data, bool reply = false);
    Q_INVOKABLE void sendText(const QString &text) { write(text.toUtf8()); }
    // The name of a program that would be lost with the pane; empty at a prompt and for a pane opened for one command.
    Q_INVOKABLE QString busyProgram() const;
    // The one that has the keyboard, the shell included; empty when it cannot be told.
    QString frontProgram() const;
    bool running() const { return m_running; }
    bool startFailed() const { return m_end.startError != 0; }
    bool lingers() const { return m_lingers; }
    QString endText() const { return m_endText; }
    int exitCode() const { return m_end.exitCode; }
    bool ownCommand() const { return !m_request.command.isEmpty(); }

    // --- what it says of itself
    QString title() const;
    QString directory() const { return m_directory; }
    // The folder a new pane opens in: the one the shell reports, else the one its process is in.
    Q_INVOKABLE QString currentDirectory() const;
    QString command() const { return m_command; }
    bool marked() const { return m_marked; }
    int progressState() const { return m_progressState; }
    int progress() const { return m_progress; }
    int bells() const { return m_bells; }
    int pointerShape() const { return m_pointerShape; } // GhosttyMouseShape, as the program asked
    bool seen() const { return m_seen; }
    void setSeen(bool seen);
    int textSteps() const { return m_textSteps; }
    void setTextSteps(int steps);

    // --- the screen
    void resize(int columns, int rows, int cellWidth, int cellHeight);
    int columns() const { return m_size.columns; }
    int rows() const { return m_size.rows; }
    void setColors(const SessionColors &colors);
    void setHistory(int lines);
    void setCursor(int style, bool blinks); // 0 bar, 1 block, 2 underline: the engine's order; a program's own choice wins
    void setClipboardReadAsks(bool asks) { m_readAsks = asks; }
    // The pane has the keyboard: only then may its program write the clipboard; a program that asked is told of the change.
    void setKeyboard(bool has);
    bool keyboard() const { return m_keyboard; }
    // Clears the screen and the history; a shell at its prompt draws it again.
    Q_INVOKABLE void clear();
    // Feeds bytes as if the program had printed them (tests, a restored text).
    void feed(const QByteArray &bytes);
    // The whole history and screen, as text with its styles (for the next session) or plain, at most `limit` bytes of its end.
    QByteArray styledText(qsizetype limit) const;
    QString plainText() const;
    // The rows in view, one a line, for screen readers; `caret`: the cursor's place in that text, -1 when it is out of view.
    QString screenText(int *caret = nullptr) const;
    // The frame to draw: a copy of the screen, brought up to date when it is taken. The engine is held until ready(), for what is
    // read beside the frame; then the program's output goes on being parsed while the rows are built. A program that asked not to
    // be drawn in the middle of its work (synchronized output) keeps the frame of that moment, for a second at most.
    class Frame
    {
    public:
        explicit Frame(Session *session);
        ~Frame();
        void ready();
        GhosttyRenderState state() const { return m_session->m_frame; }
        Frame(const Frame &) = delete;
        Frame &operator=(const Frame &) = delete;

    private:
        Session *m_session;
        bool m_holds = true;
    };

    // --- paste, selection, clipboard
    enum class Paste { Sent, Asks, Nothing };
    // Pastes `text`; Asks when it could run by itself, then nothing was sent (confirm and call again with `sure`).
    Paste paste(const QString &text, bool sure);
    QString selectedText() const;
    QString selectedHtml() const;
    bool hasSelection() const { return m_hasSelection; }
    Q_INVOKABLE void clearSelection();
    Q_INVOKABLE bool selectAll();
    Q_INVOKABLE bool selectOutput(); // of the command at the top of the view, or the last one
    void setSelection(const GhosttySelection *selection);
    Q_INVOKABLE void answerClipboardRead(const QString &text); // the program may read it this once

    // --- find
    Q_INVOKABLE void find(const QString &text); // empty ends it
    Q_INVOKABLE void findNext(bool older);
    int matchCount() const { return m_matchCount; }
    int matchIndex() const { return m_matchIndex; }
    bool searching() const { return m_searching; }
    QList<RowSpan> visibleMatches() const;

    // --- the engine, for the view
    GhosttyTerminal engine() const { return m_engine; }
    bool mode(GhosttyMode mode) const;
    // Taken by whoever touches the engine. An interface that waits goes before the reader.
    class Hold
    {
    public:
        explicit Hold(const Session *s) : m_session(s) { m_session->lock(); }
        ~Hold() { m_session->unlock(); }
        Hold(const Hold &) = delete;
        Hold &operator=(const Hold &) = delete;

    private:
        const Session *m_session;
    };

    // Text from a program, safe to show on one line: no control or direction-changing characters, at most `max` characters.
    static QString cleanText(const QString &text, int max);
    // The folder of an OSC 7 report ("file://host/path", "kitty-shell-cwd://…", a plain path); empty for another computer's.
    static QString reportedDirectory(const QByteArray &report, const QByteArray &host);

signals:
    void output(); // there is something new to draw
    void titleChanged();
    void progressChanged();
    void runningChanged();
    void bellsChanged();
    void bell();
    void seenChanged();
    void textStepsChanged();
    void selectionChanged();
    void matchesChanged();
    void pointerShapeChanged();
    void notified(const QString &title, const QString &body);
    void commandFinished(const QString &command, int exitCode, qint64 milliseconds); // -1: the shell did not say
    void clipboardWritten(const QString &text, bool primary);
    void clipboardReadAsked();
    void finished(int exitCode); // it ended and nothing keeps its pane

private:
    struct Finished {
        QString command;
        int exitCode;
        qint64 milliseconds;
    };
    struct Notice {
        QString title, body;
    };
    // Noted by the reader while it parses, taken by the interface.
    struct News {
        bool title = false, directory = false, command = false, progress = false;
        QString titleText, directoryText, commandText;
        int progressState = 0, progressValue = -1;
        int bells = 0;
        QList<Notice> notices;
        QList<Finished> finished;
        bool clipboard = false, clipboardPrimary = false, clipboardAsked = false;
        QString clipboardText;
        bool ended = false;
    };

    void lock() const
    {
        m_wanted.fetch_add(1);
        m_lock.lock();
    }
    void unlock() const
    {
        m_lock.unlock();
        m_wanted.fetch_sub(1);
    }
    void setCallbacks();
    void readLoop();
    void tell();
    void take();
    void stopReader();
    void ended(const PtyEnd &end);
    QString typedCommand() const; // under the lock: what stands after the last prompt
    void searchSome();
    void compressSome();
    void updateSelection();
    QByteArray format(GhosttyFormatterFormat format, const GhosttySelection *selection, bool unwrap) const;

    Request m_request;
    GhosttyTerminal m_engine = nullptr;
    GhosttySearch m_search = nullptr;
    GhosttyRenderState m_frame = nullptr;
    PtyProcess m_process;
    PtySize m_size;
    int m_cellWidth = 8, m_cellHeight = 16;

    mutable QRecursiveMutex m_lock;
    mutable std::atomic<int> m_wanted{0};
    QMutex m_frameLock; // the frame's; whoever needs both takes the engine's first
    std::unique_ptr<QThread> m_reader;
    std::atomic<bool> m_stop{false}, m_told{false};
    int m_wake = -1; // an eventfd: wakes the reader to stop or to finish a write
    QMutex m_outLock; // the bytes to the program, written by whoever has them, finished by the reader
    QByteArray m_out;

    News m_news; // under m_lock
    bool m_held = false; // under m_lock, with the time the hold began
    QElapsedTimer m_heldSince;
    QElapsedTimer m_commandClock;
    QString m_commandRuns; // the reader's copy of the command it times
    QByteArray m_pasting;  // what the paste in progress holds, for a program that asks for it by itself (paste events)
    bool m_looked = false; // the command was read off the screen since the lock was taken
    bool m_catchReply = false, m_caughtReply = false; // the empty answer to a clipboard read that will be asked first
    std::atomic<bool> m_readAsks{false}, m_dark{true}, m_keyboard{false};

    QString m_ownTitle, m_directory, m_command, m_endText;
    std::atomic<bool> m_running{false};
    bool m_marked = false, m_lingers = false, m_hasSelection = false, m_seen = false;
    int m_textSteps = 0;
    int m_progressState = 0, m_progress = -1, m_bells = 0, m_pointerShape = GHOSTTY_MOUSE_SHAPE_TEXT;
    PtyEnd m_end;
    QElapsedTimer m_sinceStart;
    QTimer m_holdTimer, m_progressTimer, m_searchTimer, m_idleTimer;
    bool m_searching = false;
    int m_searchStep = 0; // 1 to the next older match, -1 to the next newer one, as soon as there is one
    int m_matchCount = 0, m_matchIndex = -1;
};

} // namespace terminal
