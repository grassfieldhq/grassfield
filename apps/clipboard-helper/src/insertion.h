// grassfield-clipboard-helper --insert (docs/specs/clipboard.md, ES-7): one glyph lent to the clipboard for one paste, then what was there
// before given back. The shell (shell/services/Emoji.qml) sends the paste's keys; this process knows when the window has read the
// glyph, which no fixed delay can (a busy application reads it seconds later). It runs whether the history is on or off, keeps nothing
// on the disk, and never reads a copy marked as a password.
#pragma once

#include "wlclient.h"

#include <QByteArray>
#include <QHash>
#include <QList>
#include <QObject>
#include <QString>
#include <QTimer>

#include <functional>

class QSocketNotifier;

class Insertion : public QObject
{
public:
    // How long the copy that is on the clipboard may take to hand its data over, before the glyph is offered.
    static constexpr int kKeepReadMs = 1500;
    // What is kept to be given back, all types together.
    static constexpr qint64 kKeepBytes = 32LL * 1024 * 1024;
    // After the last read of the glyph: a window may read it once more (another type, the same one again).
    static constexpr int kQuietMs = 500;
    // How long the glyph waits for the keys: the shell answers sooner, whatever becomes of the window.
    static constexpr int kKeysMs = 10000;
    // How long a window may take to read it after the keys.
    static constexpr int kUnreadMs = 10000;

    using Output = std::function<void(const QByteArray &line)>;
    using Quit = std::function<void(int code)>;

    Insertion(QByteArray display, QString glyph, Output output, Quit quit, QObject *parent = nullptr);
    ~Insertion() override;

    // 0 when it runs, else the exit code (1: no display, 3: an unsupported compositor, 4: the session is locked).
    int start();
    // "SENT <pid>": the paste's keys were sent to a window of that process (0 or absent: not known). "CANCEL": there will be no paste.
    void command(const QByteArray &line);
    // The shell is gone: the former copy is given back at once and stays served.
    void shellGone();

private:
    enum class State { Keeping, Taking, Lent, GivenBack };
    struct Writer;

    void selection(WaylandClipboard::Offer *offer);
    void readNext();
    void readable();
    void readEnded(bool whole);
    void take();
    void send(const QByteArray &mime, int fd);
    void giveBack(const char *outcome);
    void closeWriter(Writer *w);
    // Whether the process that reads what is written to `fd` is the window's (or the compositor, which reads for an X11 window).
    bool askedByWindow(int fd) const;

    QByteArray m_display;
    QString m_glyph;
    Output m_output;
    Quit m_quit;
    WaylandClipboard *m_wl = nullptr;
    State m_state = State::Keeping;

    // The former copy: its types still to read, the one being read, what was read.
    WaylandClipboard::Offer *m_offer = nullptr;
    QList<QByteArray> m_toRead;
    QByteArray m_type;
    QByteArray m_bytes;
    int m_fd = -1;
    QSocketNotifier *m_notifier = nullptr;
    QList<QPair<QByteArray, QByteArray>> m_kept;
    qint64 m_keptBytes = 0;
    QTimer m_keepDeadline;

    bool m_sent = false;
    // The processes whose read is the window's; m_window 0: not known, any read is.
    qint64 m_window = 0;
    qint64 m_compositor = 0;
    bool m_read = false;
    QTimer m_quiet;
    QTimer m_unread;
    QList<Writer *> m_writers;
};
