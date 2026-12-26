#pragma once

#include "glancewire.h"

#include <QByteArray>
#include <QObject>

#include <memory>

class QSocketNotifier;

// Glance's side of ADR-0084: what Files says on this process's standard input, and the reports it gets on the standard output. Qt Core
// only. tests/unit/preview/tst_glanceinput.cpp.
class GlanceInput : public QObject
{
    Q_OBJECT

public:
    // `in` and `out`: file descriptors (0 and 1; the tests give their own). Nothing is read before start().
    GlanceInput(int in, int out, QObject *parent = nullptr);
    ~GlanceInput() override;
    void start();
    // `ask`: what is wanted for it, "" when Glance went to it (glancewire::Report).
    void report(const QString &path, const QString &ask = QString());

signals:
    void items(const grassfield::apps::glancewire::Items &items);
    // What changed since for items that are not on this computer.
    void away(const QList<grassfield::apps::glancewire::Away> &items);
    // The other end closed; `heard`: it had spoken. A Glance that never heard Files goes on by itself.
    void closed(bool heard);

private:
    void read();

    int m_in;
    int m_out;
    std::unique_ptr<QSocketNotifier> m_notifier;
    QByteArray m_buffer;
    int m_serial = 0;
    bool m_heard = false;
};
