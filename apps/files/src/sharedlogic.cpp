#include "sharedlogic.h"

#include "filelogic.h"
#include "taglogic.h"

#include <QCoreApplication>
#include <QHash>
#include <QSet>

namespace SharedLogic
{

namespace
{
QString tr(const char *text)
{
    return QCoreApplication::translate("SharedLogic", text);
}

// A count: `text` carries %n, each language picks its plural form (docs/specs/i18n.md).
QString tr(const char *text, const char *disambiguation, int n)
{
    return QCoreApplication::translate("SharedLogic", text, disambiguation, n);
}

void widen(Span *span, const QDateTime &when)
{
    if (!when.isValid())
        return;
    if (!span->first.isValid() || when < span->first)
        span->first = when;
    if (!span->last.isValid() || when > span->last)
        span->last = when;
}

// `value` stays while every item gives the same one.
template<typename T>
void keepShared(std::optional<T> *value, const T &next, bool first)
{
    if (first)
        *value = next;
    else if (*value && **value != next)
        value->reset();
}
}

Common common(const QList<Item> &items)
{
    Common out;
    std::optional<QString> kind, where;
    for (int i = 0; i < items.size(); i++) {
        const Item &item = items.at(i);
        item.folder ? out.folders++ : out.files++;
        keepShared(&kind, item.kind, i == 0);
        keepShared(&where, item.where, i == 0);
        widen(&out.created, item.created);
        widen(&out.modified, item.modified);
    }
    out.kind = kind.value_or(QString());
    out.where = where.value_or(QString());
    return out;
}

QString contents(int files, int folders)
{
    //: The number of folders in a selection.
    const QString some = folders == 1 ? tr("1 folder") : folders > 1 ? tr("%n folders", "", folders) : QString();
    //: The number of files in a selection.
    const QString others = files == 1 ? tr("1 file") : files > 1 ? tr("%n files", "", files) : QString();
    if (some.isEmpty() || others.isEmpty())
        return some + others;
    //: 1 the folders, 2 the files: "1 folder, 64 files".
    return tr("%1, %2").arg(some, others);
}

QString spanText(const Span &span, const QDateTime &now, const QLocale &locale)
{
    if (!span.first.isValid())
        return QString();
    const QString first = FileLogic::formatDate(span.first, now, locale);
    const QString last = FileLogic::formatDate(span.last, now, locale);
    //: The first and the last date of several items.
    return first == last ? first : tr("%1 – %2").arg(first, last);
}

CommonAccess commonAccess(const QList<ItemAccess> &items)
{
    using namespace PermissionLogic;
    CommonAccess out;
    bool first = true;
    for (const ItemAccess &item : items) {
        if (out.refusal == Refusal::None)
            out.refusal = item.refusal;
        if (item.refusal == Refusal::Gone)
            continue;
        keepShared(&out.owner, item.owner, first);
        keepShared(&out.group, item.group, first);
        for (int who = 0; who < 3; who++)
            keepShared(&out.access[who], accessOf(item.mode, Who(who)), first);
        first = false;
    }
    return out;
}

CommonTags commonTags(const QList<QStringList> &items)
{
    QHash<QString, int> counts;
    QStringList order;
    for (const QStringList &tags : items) {
        QSet<QString> seen;
        for (const QString &tag : tags) {
            const QString name = TagLogic::displayName(tag);
            if (seen.contains(name))
                continue;
            seen.insert(name);
            if (counts[name]++ == 0)
                order.append(tag);
        }
    }
    CommonTags out;
    for (const QString &tag : TagLogic::displayOrder(order)) {
        const QString name = TagLogic::displayName(tag);
        (counts.value(name) == items.size() ? out.all : out.some).append(name);
    }
    return out;
}

} // namespace SharedLogic
