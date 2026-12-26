// The colour profiles of the displays (Settings > Displays > Colour profile; audit 2, A11-41): an .icc or .icm file copied to
// $XDG_DATA_HOME/icc, where colour tools keep them, so that the display keeps its colours once the file one chose is gone. Qt Core only
// (tests/unit/settings/tst_fontfiles.cpp).
#pragma once

#include <QByteArray>
#include <QCoreApplication>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QSaveFile>
#include <QString>

namespace grassfield::settings::colorprofiles {

constexpr qint64 kMaxSize = 16LL * 1024 * 1024;

inline bool hasProfileSuffix(const QString &name)
{
    const QString suffix = QFileInfo(name).suffix().toLower();
    return suffix == QLatin1String("icc") || suffix == QLatin1String("icm");
}

// ICC.1, the header: the signature "acsp" at byte 36, and the class of a display ("mntr") at byte 12: a printer's profile would give a
// screen false colours.
inline bool isDisplayProfile(const QByteArray &data)
{
    return data.size() > 128 && data.mid(36, 4) == "acsp" && data.mid(12, 4) == "mntr";
}

// A profile's place in a line of displays.conf: an absolute path without a tab or a control character.
inline bool isProfilePath(const QString &path)
{
    if (!path.startsWith(QLatin1Char('/')) || path.toUtf8().size() > 1024 || QDir::cleanPath(path) != path || !hasProfileSuffix(path))
        return false;
    for (const QChar c : path) {
        if (c.category() == QChar::Other_Control || c.category() == QChar::Other_Format)
            return false;
    }
    return true;
}

// Copies the profile at `source` into `folder`; `error` says why not. The path of the copy.
inline QString install(const QString &source, const QString &folder, QString *error)
{
    QFile file(source);
    const QFileInfo info(source);
    if (!source.startsWith(QLatin1Char('/')) || !info.isFile() || !file.open(QIODevice::ReadOnly)) {
        *error = QCoreApplication::translate("Displays", "the file cannot be read");
        return QString();
    }
    const QByteArray data = file.read(kMaxSize + 1);
    if (data.size() > kMaxSize || !hasProfileSuffix(info.fileName()) || !isDisplayProfile(data)) {
        *error = QCoreApplication::translate("Displays", "it is not the colour profile of a display");
        return QString();
    }
    const QString target = QDir::cleanPath(folder + QLatin1Char('/') + info.fileName());
    if (QFileInfo(target).canonicalFilePath() == info.canonicalFilePath() && !info.canonicalFilePath().isEmpty())
        return target;
    QSaveFile out(target);
    if (!isProfilePath(target) || !QDir().mkpath(folder) || !out.open(QIODevice::WriteOnly) || out.write(data) != data.size() || !out.commit()) {
        *error = QCoreApplication::translate("Displays", "your colour profiles folder cannot be written");
        return QString();
    }
    return target;
}

} // namespace grassfield::settings::colorprofiles
