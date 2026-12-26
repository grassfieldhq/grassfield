#pragma once

#include "phonelogic.h"

#include <QObject>
#include <QPointer>
#include <QTimer>

class QProcess;

// The phones, tablets and players plugged in (Solid's portable players). A short child process of Files asks Solid about them and writes
// them down (childMain): to learn the name of some of them Solid talks to the device and waits for its answer, up to half a minute for a
// phone that hangs, and it can't be asked from a second thread (libimobiledevice has one subscription for the whole process, which that
// thread would take from Files and then end). Files looks when it is told to and each time a device comes or goes, one look at a time.
class Phones : public QObject
{
    Q_OBJECT

public:
    static constexpr int kDeadlineMs = 20000;

    explicit Phones(QObject *parent = nullptr);
    ~Phones() override;

    // Looks now, and from now on each time a device comes or goes.
    void follow();
    QList<PhoneLogic::Phone> list() const { return m_list; }

    static bool isChildInvocation(int argc, char **argv);
    static int childMain(int argc, char **argv);
    // Tests: another program and its arguments as the child.
    static void setReaderForTests(const QString &program, const QStringList &arguments, int deadlineMs);

signals:
    void changed();

private:
    void look();
    void ended(bool answered);

    QList<PhoneLogic::Phone> m_list;
    QPointer<QProcess> m_child;
    QTimer m_soon;
    QTimer m_deadline;
    bool m_again = false;
    bool m_follows = false;
};
