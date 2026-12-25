#include "terminalaccessible.h"

#include "terminalview.h"

#include <QAccessible>
#include <private/qaccessiblequickitem_p.h>

namespace terminal {

namespace {

class Accessible : public QAccessibleQuickItem
{
public:
    using QAccessibleQuickItem::QAccessibleQuickItem;

    QAccessible::Role role() const override { return QAccessible::Terminal; }
    QAccessible::State state() const override
    {
        QAccessible::State s = QAccessibleQuickItem::state();
        s.focusable = s.multiLine = s.selectableText = true;
        s.focused = view()->hasActiveFocus();
        return s;
    }

    // --- the text, as it was last told
    QString text(QAccessible::Text what) const override { return QAccessibleQuickItem::text(what); }
    QString text(int from, int to) const override { return view()->spokenText().mid(from, to - from); }
    int characterCount() const override { return int(view()->spokenText().size()); }
    int cursorPosition() const override { return qMax(0, view()->spokenCaret()); }
    void setCursorPosition(int) override { }
    int selectionCount() const override { return 0; } // what is selected may be out of view: Copy reads it
    void selection(int, int *from, int *to) const override { *from = *to = 0; }
    void addSelection(int, int) override { }
    void removeSelection(int) override { }
    void setSelection(int, int, int) override { }
    QString textBeforeOffset(int offset, QAccessible::TextBoundaryType type, int *from, int *to) const override
    {
        return QAccessibleTextInterface::textBeforeOffset(offset, type, from, to);
    }
    QString textAfterOffset(int offset, QAccessible::TextBoundaryType type, int *from, int *to) const override
    {
        return QAccessibleTextInterface::textAfterOffset(offset, type, from, to);
    }
    QString textAtOffset(int offset, QAccessible::TextBoundaryType type, int *from, int *to) const override
    {
        return QAccessibleTextInterface::textAtOffset(offset, type, from, to);
    }
    QRect characterRect(int offset) const override
    {
        const QStringView before = QStringView(view()->spokenText()).left(offset);
        if (offset < 0 || offset > characterCount() || view()->columns() == 0)
            return {};
        const QRectF cell = view()->cellRect(int(before.count(QLatin1Char('\n'))), int(before.size() - before.lastIndexOf(QLatin1Char('\n')) - 1));
        return cell.translated(rect().topLeft()).toRect();
    }

protected:
    void *interface_cast(QAccessible::InterfaceType type) override
    {
        return type == QAccessible::TextInterface ? static_cast<QAccessibleTextInterface *>(this) : QAccessibleQuickItem::interface_cast(type);
    }

private:
    TerminalView *view() const { return static_cast<TerminalView *>(object()); }
};

QAccessibleInterface *make(const QString &name, QObject *object)
{
    auto *view = name == QLatin1String(TerminalView::staticMetaObject.className()) ? qobject_cast<TerminalView *>(object) : nullptr;
    return view ? new Accessible(view) : nullptr;
}

} // namespace

QList<TextChange> textChanges(const QString &before, const QString &now)
{
    if (before == now)
        return {};
    // The screen scrolled when what stood lower now stands at the top. A blank screen says nothing of that.
    const QString kept = before.trimmed().isEmpty() ? QString() : before;
    for (qsizetype line = kept.indexOf(QLatin1Char('\n')); line >= 0; line = kept.indexOf(QLatin1Char('\n'), line + 1)) {
        const QStringView rest = QStringView(kept).mid(line + 1);
        if (rest.trimmed().isEmpty())
            break;
        if (now.startsWith(rest)) {
            QList<TextChange> out{{0, kept.left(line + 1), QString()}};
            if (now.size() > rest.size())
                out << TextChange{int(rest.size()), QString(), now.mid(rest.size())};
            return out;
        }
    }
    const qsizetype most = qMin(before.size(), now.size());
    qsizetype head = 0, tail = 0;
    while (head < most && before.at(head) == now.at(head))
        ++head;
    while (tail < most - head && before.at(before.size() - 1 - tail) == now.at(now.size() - 1 - tail))
        ++tail;
    return {{int(head), before.mid(head, before.size() - head - tail), now.mid(head, now.size() - head - tail)}};
}

void installAccessibility()
{
    QAccessible::installFactory(&make);
}

void announce(QQuickItem *view, const QString &before, const QString &now, int caret)
{
    for (const TextChange &c : textChanges(before, now)) {
        if (c.removed.isEmpty()) {
            QAccessibleTextInsertEvent event(view, c.at, c.inserted);
            QAccessible::updateAccessibility(&event);
        } else if (c.inserted.isEmpty()) {
            QAccessibleTextRemoveEvent event(view, c.at, c.removed);
            QAccessible::updateAccessibility(&event);
        } else {
            QAccessibleTextUpdateEvent event(view, c.at, c.removed, c.inserted);
            QAccessible::updateAccessibility(&event);
        }
    }
    if (caret >= 0) {
        QAccessibleTextCursorEvent event(view, caret);
        QAccessible::updateAccessibility(&event);
    }
}

} // namespace terminal
