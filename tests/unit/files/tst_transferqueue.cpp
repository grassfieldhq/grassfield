#include "transferqueue.h"

#include <gtest/gtest.h>

// The order of the copies and moves in progress (apps/files/src/transferqueue.h, docs/specs/files.md "Transfers").

using State = TransferQueue::State;

TEST(TransferQueue, TogetherUntilOneAtATimeIsAskedFor)
{
    TransferQueue q;
    for (const quint64 id : {7, 8, 9})
        q.add(id);
    q.add(8);
    EXPECT_EQ(q.count(), 3);
    for (const quint64 id : {7, 8, 9})
        EXPECT_EQ(q.state(id), State::Running);
    q.setOneAtATime(true);
    EXPECT_EQ(q.state(7), State::Running);
    EXPECT_EQ(q.state(8), State::Waiting);
    EXPECT_EQ(q.state(9), State::Waiting);
    q.remove(7);
    EXPECT_EQ(q.state(8), State::Running) << "the next one";
    EXPECT_EQ(q.state(9), State::Waiting);
    q.setOneAtATime(false);
    EXPECT_EQ(q.state(9), State::Running);
}

TEST(TransferQueue, APausedOneGivesItsTurn)
{
    TransferQueue q;
    q.setOneAtATime(true);
    for (const quint64 id : {1, 2, 3})
        q.add(id);
    q.pause(1);
    EXPECT_EQ(q.state(1), State::Paused);
    EXPECT_EQ(q.state(2), State::Running);
    EXPECT_EQ(q.state(3), State::Waiting);
    q.resume(1);
    EXPECT_EQ(q.state(1), State::Running) << "it had the first place";
    EXPECT_EQ(q.state(2), State::Waiting);
    // One that waits starts now: the one that ran waits.
    q.resume(3);
    EXPECT_EQ(q.place(3), 0);
    EXPECT_EQ(q.state(3), State::Running);
    EXPECT_EQ(q.state(1), State::Waiting);
    for (const quint64 id : {1, 2, 3})
        q.pause(id);
    for (const quint64 id : {1, 2, 3})
        EXPECT_EQ(q.state(id), State::Paused);
    q.resumeAll();
    EXPECT_EQ(q.state(3), State::Running);
    EXPECT_EQ(q.state(1), State::Waiting);
}

TEST(TransferQueue, TheOrderIsThePersons)
{
    TransferQueue q;
    q.setOneAtATime(true);
    for (const quint64 id : {1, 2, 3})
        q.add(id);
    q.moveUp(3);
    EXPECT_EQ(q.place(3), 1);
    EXPECT_EQ(q.state(1), State::Running);
    q.moveUp(3);
    EXPECT_EQ(q.state(3), State::Running);
    q.moveUp(3);
    EXPECT_EQ(q.place(3), 0);
    // What it does not have.
    q.pause(40);
    q.resume(40);
    q.moveUp(40);
    q.remove(40);
    EXPECT_EQ(q.place(40), -1);
    EXPECT_EQ(q.count(), 3);
}
