#pragma once

// The names in a phone's contacts, for its SMS (CN-19). The engine writes them as vCards in the person's data folder, one file a contact;
// only a name and its numbers are read here. The files go when the permission does.

#include <QDateTime>
#include <QHash>
#include <QList>
#include <QString>

namespace gf::connect {

    struct Person {
        QString     name;
        QStringList numbers;

        bool operator==(const Person&) const = default;
    };

    // One vCard (2.1, 3.0 or 4.0): the name cleaned and bounded, empty when it has none. Pure.
    Person personOf(const QByteArray& card);

    class People {
      public:
        // `dataHome`: $XDG_DATA_HOME or ~/.local/share.
        explicit People(const QString& dataHome);

        // By name.
        const QList<Person>& of(const QString& device);
        // "" when the number is nobody's there.
        QString nameOf(const QString& device, const QString& number);
        void    forget(const QString& device);

        static constexpr int kMaxPeople  = 5000;
        static constexpr int kMaxNumbers = 10;
        static constexpr int kMaxCard    = 1 << 20; // a card carries a picture

      private:
        struct Known {
            QDateTime               read;
            QList<Person>           people;
            QHash<QString, QString> names; // by the end of the number
        };
        QString folder(const QString& device) const;
        Known&  known(const QString& device);

        QString               m_dataHome;
        QHash<QString, Known> m_known;
    };

} // namespace gf::connect
