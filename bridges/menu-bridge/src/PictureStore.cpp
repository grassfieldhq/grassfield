#include "PictureStore.h"

#include <QDir>
#include <QFile>
#include <QSaveFile>

#include <sys/stat.h>
#include <unistd.h>

namespace gf::menubridge::pictures {

    Store::Store(QString directory) : m_directory(std::move(directory)) {}

    Store::~Store() {
        if (m_ready)
            QDir(m_directory).removeRecursively();
    }

    bool Store::prepare() {
        if (m_ready)
            return true;
        if (!m_directory.startsWith(QLatin1Char('/')))
            return false;
        const QByteArray local = QFile::encodeName(m_directory);
        struct stat      st{};
        if (::lstat(local.constData(), &st) == 0) {
            // Never through a link, never somebody else's directory.
            if (!S_ISDIR(st.st_mode) || st.st_uid != ::getuid() || !QDir(m_directory).removeRecursively())
                return false;
        }
        m_ready = ::mkdir(local.constData(), 0700) == 0;
        return m_ready;
    }

    QString Store::put(const QByteArray& png) {
        if (png.isEmpty() || png.size() > kMaxPictureBytes || !prepare())
            return {};
        const QString path = QStringLiteral("%1/%2.png").arg(m_directory).arg(++m_next);
        QSaveFile     file(path);
        if (!file.open(QIODevice::WriteOnly) || file.write(png) != png.size() || !file.commit())
            return {};
        m_files.append({path, png.size()});
        m_bytes += png.size();
        while (m_files.size() > kMaxPictures || m_bytes > kMaxPictureBytes)
            drop(m_files.constFirst().path);
        return path;
    }

    void Store::drop(const QString& path) {
        for (qsizetype i = 0; i < m_files.size(); ++i) {
            if (m_files.at(i).path != path)
                continue;
            m_bytes -= m_files.at(i).bytes;
            m_files.removeAt(i);
            QFile::remove(path);
            return;
        }
    }

} // namespace gf::menubridge::pictures
