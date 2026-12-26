#include "templates.h"
#include "filelogic.h"
#include "imagesize.h"
#include "workers.h"

#include <QCollator>
#include <QDir>
#include <QDirIterator>
#include <QHash>
#include <QStandardPaths>

#include <algorithm>
#include <memory>

#include <sys/stat.h>

Templates::Templates(const QString &folder, QObject *parent)
    : QObject(parent)
    , m_folder(folder)
{
    connect(&m_watcher, &QFileSystemWatcher::directoryChanged, this, &Templates::refresh);
}

QString Templates::userFolder()
{
    const QString path = QDir::cleanPath(QStandardPaths::writableLocation(QStandardPaths::TemplatesLocation));
    return path.isEmpty() || path == QLatin1String(".") || path == QDir::cleanPath(QDir::homePath()) ? QString() : path;
}

QList<Templates::Template> Templates::read(const QString &folder, const FolderStyleStore::Mounts &mounts)
{
    QString resolved;
    if (folder.isEmpty() || ImageSize::check(folder, mounts, nullptr, &resolved, S_IFDIR) != ImageSize::Refusal::None)
        return {};
    QList<Template> found;
    QDirIterator it(resolved, QDir::Files | QDir::System | QDir::NoDotAndDotDot);
    while (it.hasNext() && found.size() < kMax && !Workers::stopping()) {
        it.next();
        const QString file = it.fileName();
        if (file.endsWith(QLatin1Char('~')) || file.endsWith(QLatin1String(".desktop")))
            continue;
        QString path;
        if (ImageSize::check(it.filePath(), mounts, nullptr, &path) == ImageSize::Refusal::None)
            found.append(Template{file, path, {}});
    }
    const auto base = [](const QString &file) { return file.left(FileLogic::baseNameLength(file, false)); };
    QHash<QString, int> names;
    for (const Template &one : std::as_const(found))
        ++names[base(one.file)];
    for (Template &one : found)
        one.name = names.value(base(one.file)) > 1 ? one.file : base(one.file);
    QCollator collator;
    collator.setNumericMode(true);
    collator.setCaseSensitivity(Qt::CaseInsensitive);
    std::sort(found.begin(), found.end(), [&collator](const Template &a, const Template &b) { return collator.compare(a.name, b.name) < 0; });
    return found;
}

void Templates::refresh()
{
    if (m_folder.isEmpty())
        return;
    m_again = m_reading;
    if (m_reading)
        return;
    m_reading = true;
    auto found = std::make_shared<QList<Template>>();
    auto local = std::make_shared<bool>(false);
    Workers::run(
        this,
        [found, local, folder = m_folder, mounts = m_mounts] {
            const FolderStyleStore::Mounts table = mounts ? *mounts : FolderStyleStore::Mounts::system();
            *local = ImageSize::check(folder, table, nullptr, nullptr, S_IFDIR) == ImageSize::Refusal::None;
            *found = read(folder, table);
        },
        [this, found, local] {
            m_reading = false;
            // Watched once it is known to be there, on a disk that answers.
            if (*local && m_watcher.directories().isEmpty())
                m_watcher.addPath(m_folder);
            if (*found != m_list) {
                m_list = *found;
                emit changed();
            }
            if (m_again)
                refresh();
        });
}
