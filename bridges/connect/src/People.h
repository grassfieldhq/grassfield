#pragma once

// The names in a phone's contacts, for its SMS (CN-19). The engine writes them as vCards in the person's data folder, one file a contact;
// only a name and where it can be written to are read here. The files go when the permission does. An iPhone's come all at once, and are
// kept in memory only (PhoneTexts.h).

#include <QDateTime>
#include <QHash>
#include <QList>
#include <QString>
#include <QStringList>

namespace gf::connect {

    struct Person {
        QString     name;
        QStringList numbers;
        QStringList emails;
        QString     nickname;

        bool operator==(const Person&) const = default;
    };

    // One vCard (2.1, 3.0 or 4.0): the name cleaned and bounded, empty when it has none. Pure.
    Person personOf(const QByteArray& card);
    // What two ways to write one address have in common: the last digits of what has the form of a phone number, else its letters whatever
    // their case. "BANK24" is a name, not the number 24. "" for nothing.
    QString sameAs(const QString& address);

    // The people of one phone.
    class Contacts {
      public:
        void add(Person person); // one without a name, or that cannot be written to, is left out
        // By name.
        void                 sort();
        const QList<Person>& people() const { return m_people; }
        // Whose number or address it is, nullptr when it is nobody's.
        const Person* whose(const QString& address) const;

      private:
        QList<Person>              m_people;
        QHash<QString, qsizetype>  m_whose; // by sameAs()
    };
    // Many cards one after the other.
    Contacts contactsOf(const QByteArray& cards);

    class People {
      public:
        // `dataHome`: $XDG_DATA_HOME or ~/.local/share.
        explicit People(const QString& dataHome);

        // By name.
        const QList<Person>& of(const QString& device) { return known(device).people(); }
        // "" when the number is nobody's there.
        QString nameOf(const QString& device, const QString& number);
        void    forget(const QString& device);

        static constexpr int kMaxPeople  = 5000;
        static constexpr int kMaxNumbers = 10;
        static constexpr int kMaxCard    = 1 << 20; // a card carries a picture

      private:
        struct Known {
            QDateTime read;
            Contacts  contacts;
        };
        QString         folder(const QString& device) const;
        const Contacts& known(const QString& device);

        QString               m_dataHome;
        QHash<QString, Known> m_known;
    };

} // namespace gf::connect
