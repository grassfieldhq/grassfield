#include "searchcommand.h"

#include "filesearch.h"
#include "searchlogic.h"

#include <QDateTime>
#include <QEventLoop>
#include <QFileInfo>
#include <QJsonArray>
#include <QJsonDocument>
#include <QJsonObject>
#include <QUrl>

namespace SearchCommand
{
namespace
{
// The date a found file is sorted by: the one the first date row speaks of.
QDateTime when(const QString &path, const SearchLogic::Query &query)
{
    const QFileInfo file(path);
    for (const SearchLogic::Criterion &c : query.criteria) {
        if (c.attribute == SearchLogic::Attribute::Opened)
            return file.lastRead();
        if (c.attribute == SearchLogic::Attribute::Created)
            return file.birthTime();
        if (c.attribute == SearchLogic::Attribute::Modified)
            break;
    }
    return file.lastModified();
}

QByteArray line(const QJsonObject &object)
{
    return QJsonDocument(object).toJson(QJsonDocument::Compact) + '\n';
}
} // namespace

int run(const QStringList &arguments, const std::function<void(const QByteArray &)> &print)
{
    const auto query = arguments.size() == 1 ? SearchLogic::fromUrl(QUrl(arguments.constFirst())) : std::nullopt;
    if (!query || !SearchLogic::hasTerms(*query))
        return 2;
    FileSearchRunner runner;
    QEventLoop loop;
    QObject::connect(&runner, &FileSearchRunner::found, &loop, [&](const QStringList &paths) {
        QByteArray lines;
        for (const QString &path : paths)
            lines += line({{QStringLiteral("path"), path}, {QStringLiteral("when"), when(path, *query).toMSecsSinceEpoch()}});
        print(lines);
    });
    QObject::connect(&runner, &FileSearchRunner::done, &loop, [&](int, int lacks) {
        QJsonArray names;
        for (const auto &[flag, name] : {std::pair{FileSearch::TooManyResults, "results"}, std::pair{FileSearch::TooManyItems, "items"},
                                         std::pair{FileSearch::NoContents, "contents"}, std::pair{FileSearch::OnlyTexts, "texts"}}) {
            if (lacks & flag)
                names.append(QLatin1String(name));
        }
        print(line({{QStringLiteral("done"), true}, {QStringLiteral("lacks"), names}}));
        loop.quit();
    });
    // Nothing hidden, whatever Files shows: a sentence never speaks of those.
    runner.start(FileSearch::settingsFor(*query, false));
    loop.exec();
    return 0;
}

} // namespace SearchCommand
