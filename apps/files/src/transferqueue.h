#pragma once

#include <QList>
#include <QSet>

// The copies and moves in progress, in their order (docs/specs/files.md, "Transfers"): which run, which wait for their turn, which the
// person paused. It knows no job: FilesApp suspends and resumes them (applyTransfers).
class TransferQueue
{
public:
    enum class State { Running, Waiting, Paused };

    void add(quint64 id);
    void remove(quint64 id);
    bool contains(quint64 id) const { return m_order.contains(id); }
    qsizetype count() const { return m_order.size(); }
    // Its place, 0 for the first one; -1 for one it does not have.
    qsizetype place(quint64 id) const { return m_order.indexOf(id); }
    State state(quint64 id) const;

    void pause(quint64 id);
    // A paused one goes on, and one that waits starts: it takes the first place, and the one that ran waits (one at a time).
    void resume(quint64 id);
    void resumeAll() { m_paused.clear(); }
    void moveUp(quint64 id);

    // One at a time: the first one that is not paused runs. Else each one that is not paused runs.
    bool oneAtATime() const { return m_oneAtATime; }
    void setOneAtATime(bool on) { m_oneAtATime = on; }

private:
    QList<quint64> m_order;
    QSet<quint64> m_paused;
    bool m_oneAtATime = false;
};
