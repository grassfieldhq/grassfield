#pragma once

// One pointer and one keyboard for several devices (ADR-0093 lot C6, CN-20): when the program that moves the pointer here for another device
// (grassfield-connect-input receive) and the one that brings ours back (... return) run, and when they act. The engine's plugins open only
// once they are ready: the engine asks for its session once, and never again when nobody answers.

#include "Engine.h"
#include "Helper.h"

namespace gf::connect {

    class SharedInput : public QObject {
        Q_OBJECT

      public:
        // `program`: grassfield-connect-input.
        SharedInput(Engine& engine, const QString& program, QObject* parent = nullptr);

        // Whether this computer can do it at all ("control", "input"): not when the compositor lets no program move the pointer.
        bool possible(const QString& permission) const;

      signals:
        void changed(); // possible()
        // What the engine held is gone with the program that held it: it has to be started again.
        void lost();

      private:
        void follow();

        Engine&       m_engine;
        Helper        m_receive;
        Helper        m_return;
        QSet<QString> m_driving; // the devices that may move the pointer now
        bool          m_open = false;
    };

} // namespace gf::connect
