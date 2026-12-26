// The clipboard for Grassfield Connect (ADR-0093 D4): says that something was copied, never what. Started by
// shell/services/Connect.qml while a device that may have the clipboard is connected; a process of its own, so that the history can
// be off. It asks the shell about each copy as the history's helper does, with the same refusals (a password manager's hint, too many
// types), keeps nothing and writes nothing to disk.
#pragma once

#include "cliplogic.h"
#include "wlclient.h"

#include <QElapsedTimer>
#include <QObject>
#include <QSocketNotifier>
#include <QTimer>

#include <functional>

class Announcer : public QObject
{
public:
    using Output = std::function<void(const QByteArray &line)>;
    using Quit = std::function<void(int code)>;

    Announcer(QByteArray display, Output output, Quit quit, QObject *parent = nullptr);
    ~Announcer() override;

    // 0: running; else the exit code (as Helper::start).
    int start();
    // Y <seq> | N <seq> | R (unlocked) | P (locked) | QUIT
    void command(const QByteArray &line);

    // After the copy was read, before it is announced: the other clients of the compositor read it too.
    static constexpr int kSettleMs = 60;

private:
    void selection(WaylandClipboard::Offer *offer, bool first);
    void read();
    void readable();
    void drop();
    void updateCapture();
    void emitLine(const QList<QByteArray> &fields);

    QByteArray m_display;
    Output m_output;
    Quit m_quit;
    WaylandClipboard *m_wl = nullptr;
    bool m_shellResumed = false;

    // The copy being decided or read.
    WaylandClipboard::Offer *m_offer = nullptr;
    ClipLogic::Plan m_plan;
    quint64 m_seq = 0;
    int m_fd = -1;
    QSocketNotifier *m_readable = nullptr;
    QTimer m_deadline;
    QTimer m_settle;
    QElapsedTimer m_age;
    qint64 m_size = 0;
    bool m_content = false; // something else than blanks
    qint64 m_pid = 0;       // who wrote it, 0 unknown
};
