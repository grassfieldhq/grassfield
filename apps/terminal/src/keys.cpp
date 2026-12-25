#include "keys.h"

#include "terminalview.h"

#include <QKeySequence>
#include <QWindow>

namespace terminal {

namespace {

constexpr Qt::KeyboardModifiers kStrong = Qt::ControlModifier | Qt::AltModifier | Qt::MetaModifier;

// One name for the keys that come under two: Shift+Tab is Backtab, and the keypad has an Enter of its own.
QKeyCombination plain(int key, Qt::KeyboardModifiers modifiers)
{
    modifiers &= kStrong | Qt::ShiftModifier;
    if (key == Qt::Key_Backtab) {
        key = Qt::Key_Tab;
        modifiers |= Qt::ShiftModifier;
    } else if (key == Qt::Key_Enter) {
        key = Qt::Key_Return;
    }
    return QKeyCombination(modifiers, Qt::Key(key));
}

bool modifierAlone(int key)
{
    switch (key) {
    case Qt::Key_Shift:
    case Qt::Key_Control:
    case Qt::Key_Alt:
    case Qt::Key_AltGr:
    case Qt::Key_Meta:
    case Qt::Key_Super_L:
    case Qt::Key_Super_R:
    case Qt::Key_Hyper_L:
    case Qt::Key_Hyper_R:
    case Qt::Key_CapsLock:
    case Qt::Key_NumLock:
    case Qt::Key_ScrollLock:
    case Qt::Key_Multi_key:
        return true;
    }
    return key >= Qt::Key_Dead_Grave && key <= Qt::Key_Dead_Longsolidusoverlay;
}

bool usable(QKeyCombination keys)
{
    const int key = keys.key();
    if (key == 0 || key == Qt::Key_unknown || modifierAlone(key))
        return false;
    if (keys.keyboardModifiers() & kStrong)
        return true;
    if (key < Qt::Key_Escape) // it types a character
        return false;
    switch (key) {
    case Qt::Key_Escape:
    case Qt::Key_Tab:
    case Qt::Key_Return:
    case Qt::Key_Backspace:
    case Qt::Key_Delete:
        return false;
    }
    const bool moves = key >= Qt::Key_Insert && key <= Qt::Key_PageDown;
    return !moves || keys.keyboardModifiers() & Qt::ShiftModifier;
}

} // namespace

QString Keys::clean(const QString &keys)
{
    const QKeySequence sequence = QKeySequence::fromString(keys, QKeySequence::PortableText);
    if (sequence.count() != 1)
        return {};
    const QKeyCombination one = plain(sequence[0].key(), sequence[0].keyboardModifiers());
    return usable(one) ? QKeySequence(one).toString(QKeySequence::PortableText) : QString();
}

QString Keys::shown(const QString &keys)
{
    static const QHash<QString, const char *> names{
        {QStringLiteral("Ctrl"), QT_TR_NOOP("Ctrl")},           {QStringLiteral("Alt"), QT_TR_NOOP("Alt")},
        {QStringLiteral("Shift"), QT_TR_NOOP("Shift")},         {QStringLiteral("Meta"), QT_TR_NOOP("Super")},
        {QStringLiteral("PgUp"), QT_TR_NOOP("PageUp")},         {QStringLiteral("PgDown"), QT_TR_NOOP("PageDown")},
        {QStringLiteral("Home"), QT_TR_NOOP("Home")},           {QStringLiteral("End"), QT_TR_NOOP("End")},
        {QStringLiteral("Left"), QT_TR_NOOP("Left")},           {QStringLiteral("Right"), QT_TR_NOOP("Right")},
        {QStringLiteral("Up"), QT_TR_NOOP("Up")},               {QStringLiteral("Down"), QT_TR_NOOP("Down")},
        {QStringLiteral("Return"), QT_TR_NOOP("Return")},       {QStringLiteral("Tab"), QT_TR_NOOP("Tab")},
        {QStringLiteral("Esc"), QT_TR_NOOP("Esc")},             {QStringLiteral("Space"), QT_TR_NOOP("Space")},
        {QStringLiteral("Backspace"), QT_TR_NOOP("Backspace")}, {QStringLiteral("Del"), QT_TR_NOOP("Delete")},
        {QStringLiteral("Ins"), QT_TR_NOOP("Insert")},
    };
    QString rest = keys, out;
    // The last part may itself be a plus sign.
    for (qsizetype plus = rest.indexOf(QLatin1Char('+')); plus > 0 && plus + 1 < rest.size(); plus = rest.indexOf(QLatin1Char('+'))) {
        const QString part = rest.left(plus);
        out += (names.contains(part) ? tr(names.value(part)) : part) + QLatin1Char('+');
        rest = rest.mid(plus + 1);
    }
    return out + (names.contains(rest) ? tr(names.value(rest)) : rest);
}

void Keys::setBindings(const QVariantMap &bindings)
{
    if (bindings == m_bindings)
        return;
    m_bindings = bindings;
    m_actions.clear();
    for (auto i = m_bindings.cbegin(); i != m_bindings.cend(); ++i) {
        const QStringList all = i.value().toStringList();
        for (const QString &keys : all) {
            const QString text = clean(keys);
            if (!text.isEmpty())
                m_actions.insert(QKeySequence::fromString(text, QKeySequence::PortableText)[0].toCombined(), i.key());
        }
    }
    emit bindingsChanged();
}

void Keys::setRecording(bool recording)
{
    if (recording == m_recording)
        return;
    m_recording = recording;
    emit recordingChanged();
}

QString Keys::actionOf(const QKeyEvent &event) const
{
    const QKeyCombination keys = plain(event.key(), event.modifiers());
    const Qt::KeyboardModifiers modifiers = keys.keyboardModifiers();
    if (const QString exact = m_actions.value(keys.toCombined()); !exact.isEmpty())
        return exact;
    const bool letter = keys.key() >= Qt::Key_A && keys.key() <= Qt::Key_Z;
    // Shift that only made the sign: Ctrl++ is typed Ctrl+Shift+= on many keyboards.
    if (modifiers & Qt::ShiftModifier && keys.key() < Qt::Key_Escape && !letter) {
        const QString made = m_actions.value(QKeyCombination(modifiers & ~Qt::ShiftModifier, keys.key()).toCombined());
        if (!made.isEmpty())
            return made;
    }
    // The row of digits by its place, where a layout has other signs on it (AZERTY): the desktop sends Super+1 as that key too.
    const int place = int(event.nativeScanCode()) - 8 - 1; // evdev: KEY_1 is 2, KEY_0 is 11
    if (place >= 1 && place <= 10 && !letter)
        return m_actions.value(QKeyCombination(modifiers, Qt::Key(Qt::Key_0 + place % 10)).toCombined());
    return {};
}

bool Keys::eventFilter(QObject *watched, QEvent *event)
{
    const QEvent::Type type = event->type();
    if (type != QEvent::KeyPress && type != QEvent::ShortcutOverride)
        return false;
    const auto *key = static_cast<QKeyEvent *>(event);
    // Asked of whoever has the keyboard, before Qt looks for a shortcut of a menu. A pane keeps every key: its program's, or ours.
    if (type == QEvent::ShortcutOverride) {
        if (!m_recording && !qobject_cast<TerminalView *>(watched) && actionOf(*key).isEmpty())
            return false;
        event->accept();
        return true;
    }
    auto *window = qobject_cast<QWindow *>(watched); // the press itself: at its window, before the item in it
    if (!window)
        return false;
    if (m_recording) {
        if (modifierAlone(key->key()) || key->isAutoRepeat())
            return true;
        setRecording(false);
        const QKeyCombination keys = plain(key->key(), key->modifiers());
        emit recorded(usable(keys) ? QKeySequence(keys).toString(QKeySequence::PortableText) : QString());
        return true;
    }
    const QString action = actionOf(*key);
    return !action.isEmpty() && m_act && m_act(window, action, key->isAutoRepeat());
}

} // namespace terminal
