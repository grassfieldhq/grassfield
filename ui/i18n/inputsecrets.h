// What an input method is told about a field that holds a secret (a password, a passphrase, a key), shared by the shell's plugin and the
// apps, and with them by every process of Grassfield that shows such a field.
// Qt gives the input method of the session the whole text of the field that has the focus, and the place of the caret in it, at each key
// (Wayland's text input, fcitx5's Qt plugin: both ask with a QInputMethodQueryEvent). A secret stays in the process that asked for it:
// for a field whose own hints say hidden or sensitive, this filter answers in its place. No text, no position, a caret that does not
// move, and hints that always say "password", which Qt Quick leaves out of a field with dots: fcitx5 then uses the keyboard's layout
// alone, whatever engine is on. The field stays open to the input method: dead keys and Compose are its work in this session.
#pragma once

#include <QCoreApplication>
#include <QEvent>
#include <QInputMethodEvent>
#include <QObject>
#include <QRectF>
#include <QString>
#include <QVariant>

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

    bool eventFilter(QObject *field, QEvent *event) override
    {
        if (event->type() != QEvent::InputMethodQuery || !holdsSecret(field))
            return false;
        auto *query = static_cast<QInputMethodQueryEvent *>(event);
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
                query->setValue(asked, int(rest.value(asked).toInt() | Qt::ImhHiddenText | Qt::ImhSensitiveData | Qt::ImhNoPredictiveText | Qt::ImhNoAutoUppercase));
            } else {
                query->setValue(asked, rest.value(asked));
            }
        }
        query->accept();
        return true;
    }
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
