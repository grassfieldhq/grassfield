#pragma once

// The PNG files the bridge makes for the shell (Pixels.h), in a private directory of the session's runtime directory: emptied at
// start, each file written whole under a new name (the shell's image cache never shows an old picture for a new one), the oldest
// deleted past the caps.

#include <QByteArray>
#include <QHash>
#include <QList>
#include <QString>

namespace gf::menubridge::pictures {

    inline constexpr int    kMaxPictures     = 256;              // files of one kind
    inline constexpr qint64 kMaxPictureBytes = 24 * 1024 * 1024; // of one kind, together

    class Store {
      public:
        // `directory`: absolute. Created 0700 and emptied by the first picture; "" keeps nothing.
        explicit Store(QString directory);
        ~Store();
        Store(const Store&)            = delete;
        Store& operator=(const Store&) = delete;

        // Writes `png` as a new file and returns its path, "" when it could not. The oldest files go past the caps.
        QString put(const QByteArray& png);
        // Deletes a file of this store now.
        void    drop(const QString& path);
        int     count() const {
            return static_cast<int>(m_files.size());
        }

      private:
        struct File {
            QString path;
            qint64  bytes = 0;
        };
        bool        prepare();
        QString     m_directory;
        bool        m_ready = false;
        quint64     m_next  = 0;
        QList<File> m_files; // oldest first
        qint64      m_bytes = 0;
    };

} // namespace gf::menubridge::pictures
