#pragma once

// A program of ours run beside this one, and the words said to it on its standard input (grassfield-connect-input, SharedInput.h). It says
// "ready" when it can work; its input closed, it stops by itself, so it never outlives this one.

#include <QByteArray>
#include <QObject>
#include <QStringList>
#include <QTimer>

class QProcess;

namespace gf::connect {

    class Helper : public QObject {
        Q_OBJECT

      public:
        Helper(const QString& program, const QStringList& arguments, QObject* parent = nullptr);
        ~Helper() override;

        void want(bool on);
        bool ready() const { return m_ready; }
        // It said that it cannot work here (exit status 2): not tried again.
        bool refused() const { return m_refused; }
        void say(const QByteArray& word);

        static constexpr int kExitCannot = 2;
        static constexpr int kAgainMs    = 1000;
        static constexpr int kMaxFalls   = 3;
        static constexpr int kStopMs     = 1000;

      signals:
        void changed(); // ready(), refused()
        void fell();    // it ended by itself after it was ready

      private:
        void start();
        void ended(int status);

        QString     m_program;
        QStringList m_arguments;
        QProcess*   m_process = nullptr;
        QTimer      m_again;
        bool        m_wanted  = false;
        bool        m_ready   = false;
        bool        m_refused = false;
        int         m_falls   = 0;
    };

} // namespace gf::connect
