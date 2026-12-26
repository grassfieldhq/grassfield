// What an input method is told about a field that holds a secret (a password, a passphrase, a key), shared by the shell's plugin and the
// apps, and with them by every process of Grassfield that shows such a field.
// Qt gives the input method of the session the whole text of the field that has the focus, and the place of the caret in it, at each key
// (Wayland's text input, fcitx5's Qt plugin: both ask with a QInputMethodQueryEvent). A secret stays in the process that asked for it:
// for a field whose own hints say hidden or sensitive, this filter answers in its place. No text, no position, a caret that does not
// move, and hints that always say "password", which Qt Quick leaves out of a field with dots: fcitx5 then uses the keyboard's layout
// alone, whatever engine is on. The field stays open to the input method: dead keys and Compose are its work in this session.
// A field that opens again (the focus came from another control, the password was being checked) must say it again: text-input-v3 forgets
// everything then, and Qt 6.12 repeats a hint only when it changed since the window got the keyboard, and commits nothing when none did.
// The hints therefore change each time, by one that means nothing for a password (prefer Latin letters).
// The letters of a password keep their order: Qt queues the keys the compositor sends and hands over at once the text an input method
// gives, so on a busy computer the "ê" of "mê" came before its "m", which dots do not show. The keys that came first are delivered first.
#pragma once

#include <QCoreApplication>
#include <QEvent>
#include <QEventLoop>
#include <QInputMethodEvent>
#include <QObject>
#include <QPointer>
#include <QRectF>
#include <QString>
#include <QVariant>

#include <dlfcn.h>

namespace GrassfieldInput
{
class SecretFields : public QObject
{
public:
    using QObject::QObject;

    // The field's own answer: Qt adds "sensitive" to every field that does not show what is typed (Qt Quick's echoMode, QLineEdit's), and
    // a field that shows a secret on request says it itself (inputMethodHints).
    static bool holdsSecret(QObject *field)
    {
        QInputMethodQueryEvent hints(Qt::ImHints);
        field->event(&hints);
        return (hints.value(Qt::ImHints).toInt() & (Qt::ImhHiddenText | Qt::ImhSensitiveData)) != 0;
    }

    // The keys Qt holds in its queue. Qt's own platform code calls this function the same way (QWindowSystemInterface, a private header):
    // it is looked up by its name, so that a Qt without it costs the order of two letters at worst, never the program.
    static void deliverKeys()
    {
        using Flush = bool (*)(QEventLoop::ProcessEventsFlags);
        static const auto flush = reinterpret_cast<Flush>(
            ::dlsym(RTLD_DEFAULT, "_ZN22QWindowSystemInterface23flushWindowSystemEventsE6QFlagsIN10QEventLoop17ProcessEventsFlagEE"));
        if (flush)
            flush(QEventLoop::AllEvents);
    }

    bool eventFilter(QObject *field, QEvent *event) override
    {
        if (event->type() == QEvent::InputMethod && holdsSecret(field)) {
            const QPointer<QObject> alive(field);
            deliverKeys();
            return alive.isNull(); // a key closed it: nobody is there for the text
        }
        if (event->type() != QEvent::InputMethodQuery)
            return false;
        auto *query = static_cast<QInputMethodQueryEvent *>(event);
        if (query->queries().testFlag(Qt::ImEnabled)) {
            QInputMethodQueryEvent open(Qt::ImEnabled);
            field->event(&open);
            m_closed = m_closed || field != m_last || !open.value(Qt::ImEnabled).toBool();
            m_last = field;
        }
        if (!holdsSecret(field))
            return false;
        constexpr Qt::InputMethodQueries texts = Qt::ImSurroundingText | Qt::ImCurrentSelection | Qt::ImTextBeforeCursor | Qt::ImTextAfterCursor;
        constexpr Qt::InputMethodQueries places = Qt::ImCursorPosition | Qt::ImAnchorPosition | Qt::ImAbsolutePosition;
        constexpr Qt::InputMethodQueries carets = Qt::ImCursorRectangle | Qt::ImAnchorRectangle;
        // The rest is asked of the field: its text is not even read.
        QInputMethodQueryEvent rest(query->queries() & ~(texts | places));
        field->event(&rest);
        for (quint32 bit = 1; bit != 0; bit <<= 1) {
            const auto asked = static_cast<Qt::InputMethodQuery>(bit);
            if (!query->queries().testFlag(asked))
                continue;
            if (texts.testFlag(asked)) {
                query->setValue(asked, QString());
            } else if (places.testFlag(asked)) {
                query->setValue(asked, 0);
            } else if (carets.testFlag(asked)) {
                query->setValue(asked, QRectF(QPointF(), rest.value(asked).toRectF().size()));
            } else if (asked == Qt::ImHints) {
                if (m_closed)
                    m_latin = !m_latin;
                m_closed = false;
                query->setValue(asked, int(rest.value(asked).toInt() | Qt::ImhHiddenText | Qt::ImhSensitiveData | Qt::ImhNoPredictiveText | Qt::ImhNoAutoUppercase
                                           | (m_latin ? int(Qt::ImhPreferLatin) : 0)));
            } else {
                query->setValue(asked, rest.value(asked));
            }
        }
        query->accept();
        return true;
    }

private:
    // The input closed since the hints were last given: another object got the focus, or what has it took no text for a moment.
    bool m_closed = false;
    const QObject *m_last = nullptr; // only compared
    bool m_latin = false;
};

// Once per process, before the first field: every main() that shows a window, and the shell's plugin (tests/security/password_input.sh).
inline void keepSecrets()
{
    static bool kept = false;
    QCoreApplication *app = QCoreApplication::instance();
    if (kept || !app)
        return;
    kept = true;
    app->installEventFilter(new SecretFields(app));
}
} // namespace GrassfieldInput
