#include "SharedInput.h"

namespace gf::connect {

    namespace {
        const QString kControl = QStringLiteral("control");
        const QString kInput   = QStringLiteral("input");
    }

    SharedInput::SharedInput(Engine& engine, const QString& program, QObject* parent)
        : QObject(parent), m_engine(engine), m_receive(program, {QStringLiteral("receive")}), m_return(program, {QStringLiteral("return")}) {
        m_engine.setGate([this](const QString& permission) {
            return permission == kControl ? m_receive.ready() : permission == kInput ? m_return.ready() : true;
        });
        for (Helper* helper : {&m_receive, &m_return}) {
            connect(helper, &Helper::changed, this, [this] {
                m_open = false;
                follow();
                m_engine.reapply();
                emit changed();
            });
        }
        connect(&m_receive, &Helper::fell, this, &SharedInput::lost);
        connect(&m_engine, &Engine::changed, this, &SharedInput::follow);
        connect(&m_engine, &Engine::lockChanged, this, &SharedInput::follow);
    }

    bool SharedInput::possible(const QString& permission) const {
        return !((permission == kControl && m_receive.refused()) || (permission == kInput && m_return.refused()));
    }

    void SharedInput::follow() {
        bool          granted = false, goes = false;
        QSet<QString> driving;
        for (const Device& device : m_engine.devices()) {
            if (device.pairing != Pairing::Paired)
                continue;
            granted = granted || device.granted.contains(kControl);
            goes    = goes || m_engine.may(device.id, kInput);
            if (m_engine.may(device.id, kControl))
                driving.insert(device.id);
        }
        // Once it runs it stays as long as the engine, which holds a session with it and does not ask for another.
        m_receive.want(granted || (m_receive.ready() && m_engine.running()));
        m_return.want(goes);

        const bool open = !driving.isEmpty();
        if (open != m_open)
            m_receive.say(open ? "open" : "close");
        else if (!(m_driving - driving).isEmpty())
            m_receive.say("release"); // a device that left may have held a button
        m_open    = open;
        m_driving = driving;
    }

} // namespace gf::connect
