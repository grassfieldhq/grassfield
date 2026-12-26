#include "transferqueue.h"

void TransferQueue::add(quint64 id)
{
    if (!contains(id))
        m_order.append(id);
}

void TransferQueue::remove(quint64 id)
{
    m_order.removeAll(id);
    m_paused.remove(id);
}

TransferQueue::State TransferQueue::state(quint64 id) const
{
    if (m_paused.contains(id))
        return State::Paused;
    if (!m_oneAtATime)
        return State::Running;
    for (const quint64 other : m_order) {
        if (!m_paused.contains(other))
            return other == id ? State::Running : State::Waiting;
    }
    return State::Waiting;
}

void TransferQueue::pause(quint64 id)
{
    if (contains(id))
        m_paused.insert(id);
}

void TransferQueue::resume(quint64 id)
{
    if (!contains(id))
        return;
    m_paused.remove(id);
    if (m_oneAtATime && state(id) != State::Running)
        m_order.move(place(id), 0);
}

void TransferQueue::moveUp(quint64 id)
{
    const qsizetype at = place(id);
    if (at > 0)
        m_order.swapItemsAt(at, at - 1);
}
