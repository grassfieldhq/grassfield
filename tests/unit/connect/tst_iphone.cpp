// An iPhone's SMS and iMessages (ADR-0103 lot C7; docs/specs/connect.md CN-21 to CN-23): the format of a message, then PhoneTexts and the
// answer in a notification on a private bus, with a pretend bluetoothd, a pretend obexd and a pretend phone behind them.
#include "Management.h"
#include "bluetooth.h"

#include <QJsonArray>
#include <QJsonDocument>

#include <gtest/gtest.h>

using namespace gf::connect;
using namespace gf::connect::pretend;

namespace {

    // ---- the kind of device --------------------------------------------------------------------------------------------------------

    namespace mgmt = management;

    TEST(Management, ACommandAndItsAnswer) {
        EXPECT_EQ(mgmt::command(mgmt::kSetClass, 1, {4, 8}), (mgmt::Bytes{0x0e, 0, 1, 0, 2, 0, 4, 8}));
        EXPECT_EQ(mgmt::command(mgmt::kReadIndexes, mgmt::kNoIndex), (mgmt::Bytes{3, 0, 0xff, 0xff, 0, 0}));
        const mgmt::Bytes done{1, 0, 1, 0, 6, 0, 0x0e, 0, 0, 0x08, 0x04, 0x24};
        const auto        answer = mgmt::answerTo(mgmt::kSetClass, 1, done);
        ASSERT_TRUE(answer);
        EXPECT_EQ(answer->status, 0);
        EXPECT_EQ(answer->values.size(), 3u);
        EXPECT_EQ(mgmt::answerTo(mgmt::kSetClass, 1, {2, 0, 1, 0, 3, 0, 0x0e, 0, 0x14})->status, 0x14); // not permitted
        EXPECT_FALSE(mgmt::answerTo(mgmt::kSetClass, 0, done));                                          // another adapter's
        EXPECT_FALSE(mgmt::answerTo(mgmt::kReadInfo, 1, done));                                          // to another command
        EXPECT_FALSE(mgmt::answerTo(mgmt::kSetClass, 1, {7, 0, 1, 0, 3, 0, 0x0e, 0, 0}));                // an event
        for (std::size_t cut = 0; cut < done.size(); ++cut)
            EXPECT_FALSE(mgmt::answerTo(mgmt::kSetClass, 1, mgmt::Bytes(done.begin(), done.begin() + long(cut)))) << cut;
    }

    TEST(Management, TheAdaptersAndTheirKind) {
        EXPECT_EQ(mgmt::indexesIn({2, 0, 0, 0, 3, 0}), (std::vector<std::uint16_t>{0, 3}));
        EXPECT_EQ(mgmt::indexesIn({9, 0, 0, 0}), (std::vector<std::uint16_t>{0})); // it says more than it has
        EXPECT_TRUE(mgmt::indexesIn({}).empty() && mgmt::indexesIn({1}).empty());
        mgmt::Bytes info(20 + 249 + 11);
        info[17] = 0x0c;
        info[18] = 0x01;
        info[19] = 0x6c;
        EXPECT_EQ(mgmt::kindIn(info), (mgmt::Kind{1, 12})); // a laptop
        info[17] = 0x08;
        info[18] = 0x24;
        EXPECT_EQ(mgmt::kindIn(info), mgmt::kHandsFree);
        EXPECT_FALSE(mgmt::saysNothing(info));
        EXPECT_FALSE(mgmt::saysNothing({}));
        info.resize(19);
        EXPECT_FALSE(mgmt::kindIn(info));
    }

    // ---- the format ---------------------------------------------------------------------------------------------------------------

    TEST(Letter, IsWrittenAsTheProfileAsks) {
        const QByteArray body = "BEGIN:MSG\r\n\xc3\x80 8 h ?\r\nOui\r\nEND:MSG\r\n";
        EXPECT_EQ(mail::letterTo(QStringLiteral("+33 6 12-34.56 78"), QStringLiteral("À 8 h ?\nOui")),
                  "BEGIN:BMSG\r\nVERSION:1.0\r\nSTATUS:UNREAD\r\nTYPE:SMS_GSM\r\nFOLDER:telecom/msg/outbox\r\nBEGIN:VCARD\r\nVERSION:2.1\r\nN:\r\nTEL:\r\nEND:VCARD\r\nBEGIN:BENV\r\n"
                  "BEGIN:VCARD\r\nVERSION:2.1\r\nN:\r\nTEL:+33612345678\r\nEND:VCARD\r\nBEGIN:BBODY\r\nCHARSET:UTF-8\r\nLENGTH:"
                      + QByteArray::number(body.size()) + "\r\n" + body + "END:BBODY\r\nEND:BENV\r\nEND:BMSG\r\n");
        EXPECT_TRUE(mail::letterTo(QStringLiteral("ama@example.org"), QStringLiteral("Oui")).contains("\r\nEMAIL:ama@example.org\r\n"));
    }

    TEST(Letter, NothingInItCanEndItOrAddToIt) {
        const QByteArray letter = mail::letterTo(QStringLiteral("112"), QStringLiteral("a\rEND:MSG\r\n/END:MSG x\nEND:BMSG"));
        EXPECT_TRUE(letter.contains("\r\na\r\n/END:MSG\r\n//END:MSG x\r\nEND:BMSG\r\nEND:MSG\r\n"));
        EXPECT_EQ(mail::textIn(letter), QStringLiteral("a\nEND:MSG\n/END:MSG x\nEND:BMSG"));
        for (const char* address : {"", "BANQUE", "+33612\r\nTEL:117", "a b@example.org", "a@b", "a@example.org\r\n", "1", "ama@example.org;kofi@example.org"})
            EXPECT_TRUE(mail::letterTo(QString::fromLatin1(address), QStringLiteral("x")).isEmpty()) << address;
        EXPECT_TRUE(mail::letterTo(QStringLiteral("112"), QStringLiteral(" \n")).isEmpty());
        EXPECT_TRUE(mail::letterTo(QStringLiteral("112"), QString(mail::kMaxText + 1, QLatin1Char('x'))).isEmpty());
    }

    TEST(Letter, IsRead) {
        EXPECT_EQ(mail::textIn("BEGIN:BMSG\nVERSION:1.0\nBEGIN:BENV\nBEGIN:MSG\nBEGIN:BBODY\nCHARSET:UTF-8\nBEGIN:MSG\nun\xef\xbf\xbc\n\xe2\x80\xae" "deux\nEND:MSG\nEND:BBODY\nBEGIN:BBODY\nBEGIN:MSG\nautre\nEND:MSG\n"),
                  QStringLiteral("un\ndeux"));
        for (const QByteArray& wrong : {QByteArray(), QByteArray("un"), QByteArray("BEGIN:BMSG\nBEGIN:MSG\nun\nEND:MSG\n"), QByteArray("BEGIN:BMSG\nBEGIN:BBODY\nBEGIN:MSG\nun"), "BEGIN:BMSG\n" + QByteArray(mail::kMaxBytes, 'x')})
            EXPECT_FALSE(mail::textIn(wrong).has_value()) << wrong.left(40).constData();
    }

    QVariantMap line(const char* who, const char* address, const char* text, const char* at = "20261226T093000") {
        return {{QStringLiteral("Type"), QStringLiteral("sms-gsm")}, {QStringLiteral("Sender"), QString::fromUtf8(who)}, {QStringLiteral("SenderAddress"), QString::fromUtf8(address)},
                {QStringLiteral("Subject"), QString::fromUtf8(text)}, {QStringLiteral("Timestamp"), QString::fromLatin1(at)}, {QStringLiteral("Read"), false}};
    }

    TEST(Entry, IsReadFromTheList) {
        const QString path = QStringLiteral("/org/bluez/obex/client/session0/message42");
        const auto    one  = mail::entryOf(path, line("Ama\u202e  Mensah", "tel:+237 699 12 34 56", "On se voit ?\n\nÀ 8 h"), false);
        ASSERT_TRUE(one);
        EXPECT_EQ(one->number, 42);
        EXPECT_EQ(one->name, QStringLiteral("Ama Mensah"));
        EXPECT_EQ(one->addresses, QStringList{QStringLiteral("+237 699 12 34 56")});
        EXPECT_EQ(one->text, QStringLiteral("On se voit ?\nÀ 8 h"));
        EXPECT_FALSE(one->read || one->cut || one->file || one->sent);
        EXPECT_EQ(QDateTime::fromMSecsSinceEpoch(one->date), QDateTime(QDate(2026, 12, 26), QTime(9, 30)));
        const auto dated = mail::entryOf(path, line("", "+331", "x", "20261226T093000+0100"), false);
        ASSERT_TRUE(dated);
        EXPECT_EQ(QDateTime::fromMSecsSinceEpoch(dated->date).toUTC(), QDateTime(QDate(2026, 12, 26), QTime(8, 30), QTimeZone::UTC));

        // A picture alone, a company's name, a long text.
        const auto picture = mail::entryOf(path, line("Ama", "+331", "\uFFFC"), false);
        EXPECT_TRUE(picture && picture->file && picture->text.isEmpty());
        const auto company = mail::entryOf(path, line("BANQUE", "", "Votre code"), false);
        EXPECT_TRUE(company && company->addresses == QStringList{QStringLiteral("BANQUE")});
        const auto longer = mail::entryOf(path, line("Ama", "+331", QByteArray(255, 'x').constData()), false);
        EXPECT_TRUE(longer && longer->cut);

        // What was sent, to two people: they are at the other end.
        QVariantMap sent = line("", "", "Oui");
        sent.insert(QStringLiteral("RecipientAddress"), QStringLiteral("+237699123456;+33 1 02;0699123456"));
        const auto two = mail::entryOf(path, sent, true);
        ASSERT_TRUE(two);
        EXPECT_EQ(two->addresses, (QStringList{QStringLiteral("+237699123456"), QStringLiteral("+33 1 02")}));

        QVariantMap email = line("Ama", "ama@example.org", "x");
        email.insert(QStringLiteral("Type"), QStringLiteral("email"));
        EXPECT_FALSE(mail::entryOf(path, email, false));
        EXPECT_FALSE(mail::entryOf(QStringLiteral("/org/bluez/obex/client/session0/transfer1"), line("Ama", "+331", "x"), false));
        EXPECT_FALSE(mail::entryOf(path, line("", "", "x"), false));
        EXPECT_FALSE(mail::entryOf(path, line("Ama", "+331", "x", "hier"), false));
    }

    TEST(Entry, OnePersonIsOneConversation) {
        EXPECT_EQ(mail::threadOf({QStringLiteral("0699123456")}), mail::threadOf({QStringLiteral("+237 6 99 12 34 56")}));
        EXPECT_EQ(mail::threadOf({QStringLiteral("Ama@Example.org")}), mail::threadOf({QStringLiteral("ama@example.org")}));
        EXPECT_EQ(mail::threadOf({QStringLiteral("+331"), QStringLiteral("+332")}), mail::threadOf({QStringLiteral("+332"), QStringLiteral("+331")}));
        EXPECT_NE(mail::threadOf({QStringLiteral("BANQUE")}), mail::threadOf({QStringLiteral("POSTE")}));
        EXPECT_GE(mail::threadOf({QStringLiteral("112")}), 0);
        // A name with a number in it is a name.
        EXPECT_NE(mail::threadOf({QStringLiteral("BANK24")}), mail::threadOf({QStringLiteral("INFO24")}));
        EXPECT_NE(mail::threadOf({QStringLiteral("BANK24")}), mail::threadOf({QStringLiteral("24")}));
        EXPECT_EQ(mail::threadOf({QStringLiteral("Bank24")}), mail::threadOf({QStringLiteral("BANK24")}));
    }

    TEST(Address, IsANumberOnlyInTheFormOfOne) {
        EXPECT_EQ(sameAs(QStringLiteral("+237 6-99-12-34-56")), QStringLiteral("699123456"));
        EXPECT_EQ(sameAs(QString::fromUtf8("(0)6.99\u00a012\u201134/56")), QStringLiteral("699123456"));
        EXPECT_EQ(sameAs(QStringLiteral("*#06#")), QStringLiteral("06"));
        EXPECT_EQ(sameAs(QStringLiteral(" Ama@Example.org ")), QStringLiteral("ama@example.org"));
        EXPECT_EQ(sameAs(QStringLiteral(" BANK24")), QStringLiteral("bank24"));
        EXPECT_EQ(sameAs(QStringLiteral("+")), QStringLiteral("+"));
        EXPECT_EQ(sameAs(QString()), QString());
    }

    TEST(Entry, IsTheOneOfANotification) {
        mail::Entry entry;
        entry.addresses = {QStringLiteral("+237699123456")};
        entry.text      = QStringLiteral("On se voit demain ?");
        const QDateTime at(QDate(2026, 12, 26), QTime(9, 30));
        entry.date = at.toMSecsSinceEpoch();
        const QStringList names{QStringLiteral("Ama Mensah"), QStringLiteral("Mamie")};
        const auto        is = [&](const char* title, const char* text, int later = 0) { return mail::isThat(entry, {QString::fromUtf8(title), QString::fromUtf8(text), at.addSecs(later)}, names); };
        EXPECT_TRUE(is("Ama Mensah", "On se voit demain ?"));
        EXPECT_TRUE(is("ama", "On se voit demain ?", 60)); // the phone shows first names alone
        EXPECT_TRUE(is("Mamie", "On se voit\ndemain ?"));
        EXPECT_TRUE(is("0699 12 34 56", "On se voit demain ?"));
        EXPECT_FALSE(is("Ama Diallo", "On se voit demain ?"));
        EXPECT_FALSE(is("Kofi", "On se voit demain ?"));
        EXPECT_FALSE(is("\u2764", "On se voit demain ?"));
        EXPECT_FALSE(is("Ama", "On se voit")); // too short to be the beginning of it
        EXPECT_FALSE(is("Ama", ""));
        EXPECT_FALSE(is("Ama", "On se voit demain ?", 600));
        entry.text = QString(200, QLatin1Char('a'));
        EXPECT_TRUE(is("Ama", (QByteArray(120, 'a') + "\xe2\x80\xa6").constData()));
        entry.sent = true;
        EXPECT_FALSE(is("Ama", (QByteArray(120, 'a') + "\xe2\x80\xa6").constData()));
    }

    TEST(Contacts, AreReadFromOneFile) {
        const Contacts all = contactsOf("BEGIN:VCARD\r\nVERSION:3.0\r\nFN:Kofi\r\nEMAIL;TYPE=INTERNET:kofi@example.org\r\nEND:VCARD\r\nBEGIN:VCARD\r\nFN:Ama Mensah\r\nNICKNAME:Mamie\r\nTEL:+237699123456\r\n"
                                        "END:VCARD\r\nBEGIN:VCARD\r\nFN:Personne\r\nEND:VCARD\r\nBEGIN:VCARD\r\nFN:Coup");
        ASSERT_EQ(all.people().size(), 2);
        EXPECT_EQ(all.people().first().name, QStringLiteral("Ama Mensah"));
        EXPECT_EQ(all.whose(QStringLiteral("0699123456"))->nickname, QStringLiteral("Mamie"));
        EXPECT_EQ(all.whose(QStringLiteral("KOFI@example.org"))->name, QStringLiteral("Kofi"));
        EXPECT_EQ(all.whose(QStringLiteral("112")), nullptr);
        EXPECT_EQ(all.whose(QString()), nullptr);
        const Contacts taxi = contactsOf("BEGIN:VCARD\r\nFN:Taxi\r\nTEL:24\r\nEND:VCARD\r\n");
        EXPECT_NE(taxi.whose(QStringLiteral("24")), nullptr);
        EXPECT_EQ(taxi.whose(QStringLiteral("BANK24")), nullptr);
    }

    // With a country or without, and as it was before the numbers of a country had one more digit; two people who could be meant are nobody.
    TEST(Contacts, AreFoundByTheEndOfTheirNumber) {
        const Contacts all = contactsOf("BEGIN:VCARD\r\nFN:Freja\r\nTEL:+45 12 34 56 78\r\nEND:VCARD\r\nBEGIN:VCARD\r\nFN:Ama\r\nTEL:99 12 34 56\r\nEND:VCARD\r\nBEGIN:VCARD\r\nFN:Taxi\r\nTEL:3456\r\nEND:VCARD\r\n"
                                        "BEGIN:VCARD\r\nFN:Kofi\r\nTEL:+33 1 77 65 43 21\r\nEND:VCARD\r\nBEGIN:VCARD\r\nFN:Yao\r\nTEL:+33 2 77 65 43 21\r\nEND:VCARD\r\n");
        const auto     who = [&all](const char* number) {
            const Person* person = all.whose(QString::fromLatin1(number));
            return person ? person->name : QString();
        };
        EXPECT_EQ(who("12345678"), QStringLiteral("Freja"));
        EXPECT_EQ(who("+237699123456"), QStringLiteral("Ama"));
        EXPECT_EQ(who("3456"), QStringLiteral("Taxi"));
        EXPECT_EQ(who("123456"), QString());
        EXPECT_EQ(who("0177654321"), QStringLiteral("Kofi"));
        EXPECT_EQ(who("77654321"), QString());
        EXPECT_EQ(who("+33377654321"), QString());
    }

    // Its lines cut by quoted-printable are one, however many they are: this service waits for nothing else meanwhile.
    TEST(Contacts, AreReadInTheTimeTheyTake) {
        EXPECT_EQ(personOf("BEGIN:VCARD\r\nVERSION:2.1\r\nN;ENCODING=QUOTED-PRINTABLE:Men=\r\ns=C3=A0h;K=\r\nofi\r\nTEL:112=\r\nEND:VCARD\r\n").name, QString::fromUtf8("Kofi Mensàh"));
        QElapsedTimer time;
        time.start();
        contactsOf("BEGIN:VCARD\nN;ENCODING=QUOTED-PRINTABLE:" + QByteArray(500000, 'a') + "=\n" + QByteArray("=\n").repeated(200000) + "END:VCARD\n");
        EXPECT_LT(time.elapsed(), 3000);
    }

    // ---- with a phone --------------------------------------------------------------------------------------------------------------

    const QString kClass    = QStringLiteral("grassfield-connect-class.service");
    const QString kMessages = QStringLiteral("grassfield-connect-messages.service");
    const char*   kApp      = "com.apple.MobileSMS";

    class OnIphone : public OnBluetooth {
      protected:
        using Phone = PhoneTexts::State;

        void SetUp() override {
            OnBluetooth::SetUp();
            if (IsSkipped() || HasFatalFailure())
                return;
            bluez->paired = true;
            obex->book    = "BEGIN:VCARD\r\nFN:Ama Mensah\r\nTEL:+237699123456\r\nEND:VCARD\r\nBEGIN:VCARD\r\nFN:Kofi\r\nTEL:+33102030405\r\nEND:VCARD\r\n";
            obex->messages[1] = {QStringLiteral("Ama"), QStringLiteral("+237699123456"), QStringLiteral("Bonjour"), 4000};
            obex->messages[2] = {QStringLiteral("Ama"), QStringLiteral("0699123456"), QStringLiteral("Salut Ama"), 3000, true, true};
            obex->messages[3] = {QStringLiteral("BANQUE"), QString(), QStringLiteral("Votre code : 1234"), 2000, false};
        }
        // Its messages are allowed here, and read. `alerts`: its notifications too.
        void reads(bool alerts = false) {
            ASSERT_TRUE(obex->starts());
            start();
            ASSERT_TRUE(waitFor([this] { return phones->phones().size() == 1; }));
            ASSERT_EQ(phones->setTexts(bluez->kAddress, true), QString());
            if (alerts) {
                ASSERT_EQ(phones->setAllowed(bluez->kAddress, true), QString());
                comes();
                bluez->tell(0, 4, 999); // it says something: it is heard
                ASSERT_TRUE(is(PhoneAlerts::Phone::State::Live));
            } else {
                bluez->comes();
            }
            ASSERT_TRUE(waitFor([this] { return state() == Phone::Ready && !texts->people(bluez->kAddress).isEmpty(); }));
        }
        Phone       state() const { return texts->state(bluez->kAddress); }
        QJsonObject all() { return texts->conversations(bluez->kAddress); }
        QJsonObject with(const char* address, int count = 40) { return texts->conversation(bluez->kAddress, mail::threadOf({QString::fromLatin1(address)}), count); }
        QStringList said(const char* address) {
            QStringList out;
            const QJsonArray list = with(address).value(QLatin1String("messages")).toArray();
            for (const QJsonValue& one : list)
                out.append(one.toObject().value(QLatin1String("text")).toString());
            return out;
        }
        void rings(quint32 id, const char* title, const char* text, const char* subtitle = "", const char* app = kApp) {
            bluez->news[id] = {app, title, text, at(0), "", "Effacer", subtitle};
            bluez->tell(0, 16, id);
        }
        QVariantMap hints(int at) const { return qdbus_cast<QVariantMap>(server.shown.value(at).value(6)); }
    };

    // Not allowed: nothing is started, nothing is asked, and this computer stays what it is.
    TEST_F(OnIphone, NothingHappensUnasked) {
        ASSERT_TRUE(obex->starts());
        start();
        bluez->comes();
        ASSERT_TRUE(waitFor([this] { return phones->phones().size() == 1; }));
        EXPECT_FALSE(waitFor([this] { return !obex->opened.isEmpty() || !units.isEmpty(); }, 300));
        EXPECT_EQ(all().value(QLatin1String("state")).toString(), QStringLiteral("off"));
        EXPECT_TRUE(with("+237699123456").isEmpty());
        QString error;
        texts->write(bluez->kAddress, {QStringLiteral("+33102030405")}, QStringLiteral("x"), [&error](const QString& e) { error = e; });
        EXPECT_EQ(error, QStringLiteral("unknown"));
        EXPECT_EQ(phones->setTexts(QStringLiteral("00:00:00:00:00:00"), true), QStringLiteral("unknown"));
    }

    TEST_F(OnIphone, ItsMessagesAreConversations) {
        reads();
        EXPECT_EQ(obex->opened, (QStringList{QStringLiteral("map AA:BB:CC:DD:EE:0F"), QStringLiteral("pbap AA:BB:CC:DD:EE:0F")}));
        EXPECT_TRUE(units.contains(QStringLiteral("RestartUnit ") + kClass));
        EXPECT_FALSE(units.contains(QStringLiteral("StartUnit ") + kMessages)); // there is an obexd already
        EXPECT_EQ(obex->filters.first().value(QStringLiteral("SubjectLength")).toInt(), 255);
        EXPECT_EQ(Grants(m_dir.path()).texts(), QStringList{bluez->kAddress});

        const QJsonArray threads = all().value(QLatin1String("threads")).toArray();
        ASSERT_EQ(threads.size(), 2);
        EXPECT_EQ(threads.at(0).toObject().value(QLatin1String("text")).toString(), QStringLiteral("Votre code : 1234"));
        EXPECT_FALSE(threads.at(0).toObject().value(QLatin1String("read")).toBool(true));
        EXPECT_EQ(threads.at(1).toObject().value(QLatin1String("state")).toString(), QStringLiteral("sent"));
        EXPECT_EQ(threads.at(1).toObject().value(QLatin1String("people")).toArray().first().toObject().value(QLatin1String("name")).toString(), QStringLiteral("Ama Mensah"));
        EXPECT_EQ(said("+237699123456"), (QStringList{QStringLiteral("Bonjour"), QStringLiteral("Salut Ama")}));
        EXPECT_TRUE(with("+237699123456").value(QLatin1String("answers")).toBool());
        EXPECT_TRUE(with("+237699123456", 1).value(QLatin1String("more")).toBool());
        EXPECT_FALSE(with("BANQUE").value(QLatin1String("answers")).toBool(true));
        EXPECT_TRUE(texts->conversation(bluez->kAddress, 12, 40).isEmpty());
        // The files obexd wrote for us are gone.
        for (const QString& file : std::as_const(obex->files))
            EXPECT_FALSE(QFile::exists(file));
    }

    TEST_F(OnIphone, ANewOneComes) {
        reads();
        int  told = 0;
        QObject::connect(texts.get(), &PhoneTexts::changed, texts.get(), [&told](const QString&, qint64 thread) { told += thread == mail::threadOf({QStringLiteral("+33102030405")}); });
        obex->came(9, {QStringLiteral("Kofi"), QStringLiteral("+33102030405"), QStringLiteral("Je suis là"), 0, false});
        ASSERT_TRUE(waitFor([this] { return said("+33102030405") == QStringList{QStringLiteral("Je suis là")}; }));
        EXPECT_GE(told, 1);
        // Read on the phone since, and nothing else changed.
        obex->messages[9].read = true;
        obex->came(10, {QStringLiteral("Kofi"), QStringLiteral("+33102030405"), QStringLiteral("Et toi ?"), 0, false});
        ASSERT_TRUE(waitFor([this] { return said("+33102030405").size() == 2; }));
        EXPECT_LE(obex->filters.last().value(QStringLiteral("MaxCount")).toInt(), TextSession::kFew);
    }

    TEST_F(OnIphone, ALongOneIsAskedForWhole) {
        const QString whole = QString(300, QLatin1Char('a')) + QStringLiteral(" fin");
        obex->messages[5]   = {QStringLiteral("Kofi"), QStringLiteral("+33102030405"), QString(), 10, true, false, whole};
        reads();
        ASSERT_TRUE(waitFor([&] { return said("+33102030405") == QStringList{whole}; }));
        // Listed again, cut again: what was read stays.
        obex->came(6, {QStringLiteral("Kofi"), QStringLiteral("+33102030405"), QStringLiteral("Oui"), 0});
        ASSERT_TRUE(waitFor([&] { return said("+33102030405") == (QStringList{whole, QStringLiteral("Oui")}); }));
    }

    TEST_F(OnIphone, AnAnswerIsHandedToIt) {
        reads();
        QStringList ends;
        const auto  end = [&ends](const QString& error) { ends.append(error.isEmpty() ? QStringLiteral("done") : error); };
        obex->messages[4] = {QStringLiteral("Ama"), QStringLiteral("+237699123456"), QStringLiteral("Tu viens ?"), 0, false};
        obex->came(4, obex->messages[4]);
        ASSERT_TRUE(waitFor([this] { return said("+237699123456").size() == 3; }));
        texts->answer(bluez->kAddress, mail::threadOf({QStringLiteral("+237699123456")}), QStringLiteral("Oui, à 8 h"), end);
        ASSERT_TRUE(waitFor([&] { return ends.size() == 1; }));
        EXPECT_EQ(ends, QStringList{QStringLiteral("done")});
        ASSERT_EQ(obex->letters.size(), 1);
        EXPECT_TRUE(obex->letters.first().contains("TEL:+237699123456\r\n"));
        EXPECT_EQ(mail::textIn(obex->letters.first()), QStringLiteral("Oui, à 8 h"));
        EXPECT_EQ(obex->folders.first(), QStringLiteral("outbox"));
        // It is in the conversation, last, and what it answers was read.
        EXPECT_EQ(said("+237699123456").last(), QStringLiteral("Oui, à 8 h"));
        EXPECT_TRUE(waitFor([this] { return obex->marked == QStringList{QStringLiteral("message4")}; }));
        // The phone's own copy takes its place.
        obex->messages[20] = {QStringLiteral("Ama"), QStringLiteral("+237699123456"), QStringLiteral("Oui, à 8 h"), 0, true, true};
        obex->came(21, {QStringLiteral("Kofi"), QStringLiteral("+33102030405"), QStringLiteral("Ha"), 0});
        ASSERT_TRUE(waitFor([this] { return said("+33102030405").size() == 1; }));
        EXPECT_EQ(said("+237699123456").count(QStringLiteral("Oui, à 8 h")), 1);

        // What cannot be answered, what cannot be written to, and what the phone refuses.
        texts->answer(bluez->kAddress, mail::threadOf({QStringLiteral("BANQUE")}), QStringLiteral("x"), end);
        texts->answer(bluez->kAddress, 12, QStringLiteral("x"), end);
        texts->write(bluez->kAddress, {QStringLiteral("112"), QStringLiteral("113")}, QStringLiteral("x"), end);
        EXPECT_EQ(ends.mid(1), (QStringList{QStringLiteral("invalid"), QStringLiteral("unknown"), QStringLiteral("invalid")}));
        obex->end = QStringLiteral("error");
        texts->write(bluez->kAddress, {QStringLiteral("112")}, QStringLiteral("x"), end);
        ASSERT_TRUE(waitFor([&] { return ends.size() == 5; }));
        EXPECT_EQ(ends.last(), QStringLiteral("failed"));
        EXPECT_TRUE(said("112").isEmpty());
        // It left before it said what became of it: neither taken nor refused, it says so, and it is not in the conversation.
        obex->end.clear();
        texts->write(bluez->kAddress, {QStringLiteral("113")}, QStringLiteral("y"), end);
        ASSERT_TRUE(waitFor([this] { return obex->letters.size() == 3; }));
        bluez->leaves();
        ASSERT_TRUE(waitFor([&] { return ends.size() == 6; }));
        EXPECT_EQ(ends.last(), PhoneTexts::kUnconfirmed);
        EXPECT_EQ(state(), Phone::Away);
        for (const QString& file : std::as_const(obex->files))
            EXPECT_FALSE(QFile::exists(file)) << qPrintable(file);
    }

    // A phone without the folder of its messages gives none: the list of another folder is not taken for them.
    TEST_F(OnIphone, OneWithoutTheFolderIsRefused) {
        ASSERT_TRUE(obex->starts());
        obex->lost = true;
        start();
        bluez->comes();
        ASSERT_TRUE(waitFor([this] { return phones->phones().size() == 1; }));
        ASSERT_EQ(phones->setTexts(bluez->kAddress, true), QString());
        ASSERT_TRUE(waitFor([this] { return state() == Phone::Refused; }));
        EXPECT_TRUE(waitFor([this] { return obex->closed.size() == 1; })); // the session is given back
        EXPECT_TRUE(obex->filters.isEmpty());
    }

    // Its owner has not allowed it there: it is said, and tried again.
    TEST_F(OnIphone, OneThatRefusesIsTriedAgain) {
        ASSERT_TRUE(obex->starts());
        obex->refuses = {QStringLiteral("map")};
        start();
        bluez->comes();
        ASSERT_TRUE(waitFor([this] { return phones->phones().size() == 1; }));
        ASSERT_EQ(phones->setTexts(bluez->kAddress, true), QString());
        ASSERT_TRUE(waitFor([this] { return state() == Phone::Refused; }));
        EXPECT_EQ(all().value(QLatin1String("state")).toString(), QStringLiteral("refused"));
        obex->refuses.clear();
        EXPECT_TRUE(waitFor([this] { return state() == Phone::Ready; }, TextSession::kFirstRetryMs + 3000));
    }

    // obexd is started for a phone that is there and stopped after it; the kind of device follows the permission.
    TEST_F(OnIphone, WhatItNeedsRunsOnlyForIt) {
        start();
        ASSERT_TRUE(waitFor([this] { return phones->phones().size() == 1; }));
        ASSERT_EQ(phones->setTexts(bluez->kAddress, true), QString());
        EXPECT_TRUE(waitFor([this] { return units == QStringList{QStringLiteral("RestartUnit ") + kClass}; }));
        bluez->becomes(0x240408);
        bluez->comes();
        ASSERT_TRUE(waitFor([this] { return units.contains(QStringLiteral("StartUnit ") + kMessages); }));
        EXPECT_EQ(state(), Phone::Waiting);
        ASSERT_TRUE(obex->starts());
        ASSERT_TRUE(waitFor([this] { return state() == Phone::Ready; }));
        bluez->leaves();
        ASSERT_TRUE(waitFor([this] { return units.last() == QStringLiteral("StopUnit ") + kMessages; }));
        EXPECT_EQ(state(), Phone::Away);
        EXPECT_EQ(units.count(QStringLiteral("RestartUnit ") + kClass), 1);
        ASSERT_EQ(phones->setTexts(bluez->kAddress, false), QString());
        EXPECT_EQ(units.last(), QStringLiteral("StopUnit ") + kClass);
        EXPECT_TRUE(Grants(m_dir.path()).texts().isEmpty());
    }

    // bluetoothd puts the kind back now and then: each time it is said again. One that never keeps it is left after a few times.
    TEST_F(OnIphone, TheKindIsSaidAgainEachTimeItIsLost) {
        start();
        HandsFree kind(*bluetooth, [this](const QString& unit, const QString& verb) { units.append(verb + QLatin1Char(' ') + unit); });
        kind.setTimes(1, 40);
        kind.want(true);
        // How many are told for one loss depends on how soon the kind comes back: it is the next loss that must be answered.
        qsizetype before = 0;
        for (int i = 0; i < HandsFree::kTries + 2; ++i) {
            ASSERT_TRUE(waitFor([&] { return units.size() > before; })) << i;
            bluez->becomes(0x240408);
            ASSERT_TRUE(waitFor([this] { return bluetooth->adapterClass() == 0x240408; }));
            before = units.size();
            waitFor([] { return false; }, 60);
            bluez->becomes(0x6c010c);
        }
        ASSERT_TRUE(waitFor([&] { return units.size() > before; }));

        // Lost again and again without having stayed: five, and no more.
        kind.want(false);
        units.clear();
        kind.setTimes(1, 60000);
        kind.want(true);
        for (int i = 0; i < 3 * HandsFree::kTries; ++i) {
            bluez->becomes(0x240408);
            ASSERT_TRUE(waitFor([this] { return bluetooth->adapterClass() == 0x240408; }));
            bluez->becomes(0x6c010c);
            ASSERT_TRUE(waitFor([this] { return bluetooth->adapterClass() == 0x6c010c; }));
            waitFor([] { return false; }, 5);
        }
        EXPECT_TRUE(waitFor([&] { return units.size() >= HandsFree::kTries; }));
        waitFor([] { return false; }, 60);
        EXPECT_EQ(units.size(), HandsFree::kTries);
        // Bluetooth off, then on: it is tried again.
        bluez->becomes(0);
        ASSERT_TRUE(waitFor([this] { return bluetooth->adapterClass() == 0; }));
        bluez->becomes(0x6c010c);
        EXPECT_TRUE(waitFor([&] { return units.size() > HandsFree::kTries; }));
    }

    // While a phone is added, for the phone to see it; and an iPhone paired already is in the list without its notification service.
    TEST_F(OnIphone, OneThatIsAddedSeesWhatItGivesItsMessagesTo) {
        bluez->uuids    = {QStringLiteral("00001132-0000-1000-8000-00805f9b34fb")};
        bluez->modalias = QStringLiteral("bluetooth:v004Cp7A12d1A00");
        start();
        EXPECT_FALSE(waitFor([this] { return !phones->phones().isEmpty(); }, 300)); // a pair of earphones, for all it says
        bluez->icon = QStringLiteral("phone");
        TearDown();
        OnBluetooth::SetUp();
        bluez->paired   = true;
        bluez->uuids    = {QStringLiteral("00001132-0000-1000-8000-00805f9b34fb")};
        bluez->modalias = QStringLiteral("bluetooth:v004Cp7A12d1A00");
        bluez->icon     = QStringLiteral("phone");
        start();
        ASSERT_TRUE(waitFor([this] { return phones->phones().size() == 1; }));
        phones->invite(true);
        EXPECT_EQ(units, QStringList{QStringLiteral("RestartUnit ") + kClass});
        EXPECT_TRUE(waitFor([this] { return bluez->set.contains(QStringLiteral("Discoverable true")); }));
        phones->invite(false);
        EXPECT_EQ(units.last(), QStringLiteral("StopUnit ") + kClass);
    }

    // ---- the answer in the notification -------------------------------------------------------------------------------------------

    TEST_F(OnIphone, AMessageIsAnsweredInItsNotification) {
        reads(true);
        obex->came(4, {QStringLiteral("Ama"), QStringLiteral("+237699123456"), QStringLiteral("Tu viens ?"), 0, false});
        rings(1, "Ama", "Tu viens ?");
        ASSERT_TRUE(shown(1));
        EXPECT_EQ(server.actions(0), (QStringList{QStringLiteral("inline-reply"), QStringLiteral("Reply"), QStringLiteral("negative"), QStringLiteral("Effacer")}));
        EXPECT_EQ(hints(0).value(QStringLiteral("x-kde-reply-placeholder-text")).toString(), QStringLiteral("Reply to Ama"));
        EXPECT_TRUE(hints(0).value(QStringLiteral("resident")).toBool());

        // Refused first: the notification stays, with what was typed.
        obex->end = QStringLiteral("error");
        says("NotificationReplied", {1u, QStringLiteral(" J’arrive ")});
        ASSERT_TRUE(shown(2));
        EXPECT_EQ(server.text(1, 3), QStringLiteral("Your reply to Ama was not sent"));
        EXPECT_EQ(hints(1).value(QStringLiteral("x-kde-origin-name")).toString(), hints(0).value(QStringLiteral("x-kde-origin-name")).toString());
        EXPECT_FALSE(hints(1).value(QStringLiteral("x-kde-origin-name")).toString().isEmpty());
        EXPECT_TRUE(server.closed.isEmpty());
        obex->end = QStringLiteral("complete");
        says("NotificationReplied", {1u, QStringLiteral(" J’arrive ")});
        ASSERT_TRUE(waitFor([this] { return server.closed == QList<uint>{1}; }));
        EXPECT_TRUE(obex->letters.last().contains("TEL:+237699123456\r\n"));
        EXPECT_EQ(mail::textIn(obex->letters.last()), QStringLiteral("J’arrive"));
        EXPECT_EQ(said("+237699123456").last(), QStringLiteral("J’arrive"));
        EXPECT_EQ(server.shown.size(), 2);
    }

    // The list has it later than the notification: the notification is there already, and the field comes to it without a sound.
    TEST_F(OnIphone, TheFieldCanComeLater) {
        reads(true);
        rings(1, "Ama", "Tu viens ?");
        ASSERT_TRUE(shown(1));
        EXPECT_FALSE(server.actions(0).contains(QStringLiteral("inline-reply")));
        obex->came(4, {QStringLiteral("Ama"), QStringLiteral("+237699123456"), QStringLiteral("Tu viens ?"), 0, false});
        ASSERT_TRUE(shown(2));
        EXPECT_EQ(server.shown[1].value(1).toUInt(), 1u); // in its place
        EXPECT_TRUE(server.actions(1).contains(QStringLiteral("inline-reply")));
        EXPECT_TRUE(hints(1).value(QStringLiteral("suppress-sound")).toBool());
    }

    // The phone gives no way to answer WhatsApp and Messenger: their own pages are one click away, WhatsApp's on the right conversation.
    TEST_F(OnIphone, WhatsAppIsAnsweredOnItsPage) {
        obex->book += "BEGIN:VCARD\r\nFN:Local\r\nTEL:0612345678\r\nEND:VCARD\r\nBEGIN:VCARD\r\nFN:Deux\r\nTEL:+331\r\nTEL:+332\r\nEND:VCARD\r\n";
        reads(true);
        const auto opens = [this](quint32 id, const char* who, const char* subtitle, const char* app) {
            const int before = int(launched.size());
            rings(id, who, "Coucou", subtitle, app);
            EXPECT_TRUE(shown(int(id)));
            EXPECT_FALSE(server.actions(int(id) - 1).contains(QStringLiteral("inline-reply")));
            says("ActionInvoked", {uint(id), QStringLiteral("web")});
            EXPECT_TRUE(waitFor([&] { return launched.size() == before + 1; }));
            return launched.value(before).section(QLatin1Char(' '), 1);
        };
        EXPECT_EQ(opens(1, "Ama Mensah", "", "net.whatsapp.WhatsApp"), QStringLiteral("https://web.whatsapp.com/send?phone=237699123456"));
        EXPECT_EQ(server.actions(0), (QStringList{QStringLiteral("negative"), QStringLiteral("Effacer"), QStringLiteral("web"), QStringLiteral("Reply in WhatsApp Web")}));
        EXPECT_EQ(opens(2, "Ama Mensah", "Kofi", "net.whatsapp.WhatsApp"), QStringLiteral("https://web.whatsapp.com/")); // a group with a person's name
        EXPECT_EQ(opens(3, "Local", "", "net.whatsapp.WhatsAppSMB"), QStringLiteral("https://web.whatsapp.com/"));
        EXPECT_EQ(opens(4, "Deux", "", "net.whatsapp.WhatsApp"), QStringLiteral("https://web.whatsapp.com/"));
        EXPECT_EQ(opens(5, "Personne", "", "net.whatsapp.WhatsApp"), QStringLiteral("https://web.whatsapp.com/"));
        EXPECT_EQ(opens(6, "Ama Mensah", "", "com.facebook.Messenger"), QStringLiteral("https://www.facebook.com/messages"));
        rings(7, "Ama Mensah", "Coucou", "", "net.example.Chat");
        ASSERT_TRUE(shown(7));
        EXPECT_FALSE(server.actions(6).contains(QStringLiteral("web")));
    }

    // No field where an answer could go to somebody else, or to nobody.
    TEST_F(OnIphone, WithoutCertaintyThereIsNoField) {
        reads(true);
        obex->came(4, {QStringLiteral("Ama"), QStringLiteral("+237699123456"), QStringLiteral("On y va"), 0, false});
        rings(1, "Ama", "On y va", "To you & Kofi"); // a group
        ASSERT_TRUE(shown(1));
        EXPECT_EQ(server.text(0, 4), QStringLiteral("To you &amp; Kofi\nOn y va"));
        rings(2, "Kofi", "On y va"); // Ama's words, not Kofi's
        rings(3, "BANQUE", "Votre code");
        rings(4, "Ama", "On y va", "", "net.whatsapp.WhatsApp");
        ASSERT_TRUE(shown(4));
        for (int i = 0; i < 4; ++i)
            EXPECT_FALSE(server.actions(i).contains(QStringLiteral("inline-reply"))) << i;
        // Two people with one name, who say the same.
        obex->messages[5] = {QStringLiteral("Awa"), QStringLiteral("+221770000001"), QStringLiteral("Ok"), 0, false};
        obex->came(6, {QStringLiteral("Awa"), QStringLiteral("+221770000002"), QStringLiteral("Ok"), 0, false});
        ASSERT_TRUE(waitFor([this] { return said("+221770000002").size() == 1; }));
        rings(5, "Awa", "Ok");
        ASSERT_TRUE(shown(5));
        EXPECT_FALSE(server.actions(4).contains(QStringLiteral("inline-reply")));
        // Once seen on the phone it goes, also while the one who wrote is looked for.
        rings(6, "Kofi", "Rien");
        bluez->tell(2, 0, 6);
        EXPECT_FALSE(waitFor([this] { return server.shown.size() > 5; }, PhoneAlerts::kFindMs + 500));
    }

} // namespace
