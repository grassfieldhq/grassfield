// The Terminal's own keys (docs/specs/terminal.md, Keys): the one place that turns a key press into an action, for every window of the
// app. The menus and the command palette show the same keys and never take them: the press is answered here, before Qt looks for a
// shortcut, and what is not ours goes to the program in the pane.
#pragma once

#include <QHash>
#include <QKeyEvent>
#include <QObject>
#include <QString>
#include <QVariantMap>
#include <functional>

class QWindow;

namespace terminal {

class Keys : public QObject
{
    Q_OBJECT
    // The keys of each action by its id, as texts: {"new-tab": ["Ctrl+Shift+T"]}.
    Q_PROPERTY(QVariantMap bindings READ bindings WRITE setBindings NOTIFY bindingsChanged)
    // Keys that can be an action's are told with recorded() and do nothing else (the settings, "press the new keys"); the others,
    // Tab, Return and Escape first, still serve the window that asks.
    Q_PROPERTY(bool recording READ recording WRITE setRecording NOTIFY recordingChanged)

public:
    // Does the action in that window; false when it has nothing to do there: the key then goes on to the pane.
    using Act = std::function<bool(QWindow *window, const QString &action, bool repeated)>;

    using QObject::QObject;
    void setAct(Act act) { m_act = std::move(act); }

    QVariantMap bindings() const { return m_bindings; }
    void setBindings(const QVariantMap &bindings);
    bool recording() const { return m_recording; }
    void setRecording(bool recording);

    // The action of a press, empty for none.
    QString actionOf(const QKeyEvent &event) const;
    // The keys as they are written in the settings, or empty when they cannot be an action's: a key that types, or a modifier alone.
    Q_INVOKABLE static QString clean(const QString &keys);
    // The same for a person: "Ctrl+Maj+Page préc.".
    Q_INVOKABLE static QString shown(const QString &keys);

    bool eventFilter(QObject *watched, QEvent *event) override;

signals:
    void bindingsChanged();
    void recordingChanged();
    void recorded(const QString &keys);

private:
    Act m_act;
    QVariantMap m_bindings;
    QHash<int, QString> m_actions; // by key and modifiers
    bool m_recording = false;
};

} // namespace terminal
