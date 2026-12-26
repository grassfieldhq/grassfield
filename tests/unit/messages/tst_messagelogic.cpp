// What the answers of grassfield-connect become in Grassfield Messages (apps/messages/src/messagelogic.h; docs/specs/messages.md).
#include "messagelogic.h"
#include "rowmodel.h"

#include <QJsonArray>
#include <QJsonDocument>

#include <gtest/gtest.h>

using namespace messages;

namespace {

QJsonObject json(const char *text)
{
    const QJsonDocument d = QJsonDocument::fromJson(text);
    EXPECT_TRUE(d.isObject()) << text;
    return d.object();
}

// Saturday 26 December 2026, 14:30.
QDateTime now()
{
    return QDateTime(QDate(2026, 12, 26), QTime(14, 30));
}

qint64 at(int daysAgo, int hour, int minute)
{
    return QDateTime(QDate(2026, 12, 26).addDays(-daysAgo), QTime(hour, minute)).toMSecsSinceEpoch();
}

const QLocale kLocale(QLocale::French, QLocale::France);

QStringList of(const QVariantList &rows, const char *key)
{
    QStringList out;
    for (const QVariant &row : rows)
        out.append(row.toMap().value(QLatin1String(key)).toString());
    return out;
}

} // namespace

TEST(MessageLogic, PhonesAreThePairedOnesTheHereFirst)
{
    const auto phones = phonesOf(R"({"version": 1, "devices": [
        {"id": "a", "name": "Old phone", "kind": "phone", "pairing": "paired", "reachable": false, "usable": [], "allowed": {"messages": true}},
        {"id": "b", "name": "Pixel\n9", "kind": "phone", "pairing": "paired", "reachable": true, "usable": ["files", "messages"], "allowed": {"messages": true}},
        {"id": "c", "name": "Tablet", "kind": "tablet", "pairing": "paired", "reachable": true, "usable": ["files"], "allowed": {}},
        {"id": "d", "name": "SIM tablet", "kind": "tablet", "pairing": "paired", "reachable": true, "usable": ["messages"], "allowed": {"messages": false}},
        {"id": "e", "name": "Stranger", "kind": "phone", "pairing": "none", "reachable": true, "usable": ["messages"], "allowed": {"messages": true}}]})");
    ASSERT_EQ(phones.size(), 3);
    EXPECT_EQ(phones.at(0), (Phone{QStringLiteral("b"), QStringLiteral("Pixel 9"), true, true, true}));
    EXPECT_EQ(phones.at(1), (Phone{QStringLiteral("d"), QStringLiteral("SIM tablet"), true, true, false}));
    EXPECT_EQ(phones.at(2), (Phone{QStringLiteral("a"), QStringLiteral("Old phone"), false, false, true}));
    EXPECT_TRUE(phonesOf(R"({"version": 2, "devices": [{"id": "b", "name": "x", "kind": "phone", "pairing": "paired"}]})").isEmpty());
    EXPECT_TRUE(phonesOf("nothing").isEmpty());
}

// The iPhones, which give theirs over Bluetooth; one that also has KDE Connect's app is there once.
TEST(MessageLogic, AnIPhoneIsAPhoneToo)
{
    const auto phones = phonesOf(R"({"version": 1, "devices": [
        {"id": "a", "name": "Ewa’s iPhone", "kind": "phone", "pairing": "paired", "reachable": true, "usable": ["files"], "allowed": {}},
        {"id": "b", "name": "Pixel", "kind": "phone", "pairing": "paired", "reachable": true, "usable": ["messages"], "allowed": {"messages": true}}],
        "alerts": {"phones": [{"address": "AA:BB:CC:DD:EE:0F", "name": "Ewa’s iPhone", "connected": true, "messages": true},
                              {"address": "AA:BB:CC:DD:EE:10", "name": "Pixel", "connected": false, "messages": false}, {"name": "x"}, 3]}})");
    ASSERT_EQ(phones.size(), 3);
    EXPECT_EQ(phones.at(0), (Phone{QStringLiteral("AA:BB:CC:DD:EE:0F"), QStringLiteral("Ewa’s iPhone"), true, true, true, true}));
    EXPECT_EQ(phones.at(1).id, QStringLiteral("b"));
    EXPECT_EQ(phones.at(2), (Phone{QStringLiteral("AA:BB:CC:DD:EE:10"), QStringLiteral("Pixel"), false, true, false, true}));
}

TEST(MessageLogic, OnePersonWhateverTheWriting)
{
    EXPECT_TRUE(samePerson(QStringLiteral("06 12 34 56 78"), QStringLiteral("+33612345678")));
    EXPECT_TRUE(samePerson(QStringLiteral("Ama@Example.org"), QStringLiteral("ama@example.org")));
    EXPECT_FALSE(samePerson(QStringLiteral("ama@example.org"), QStringLiteral("kofi@example.org")));
    EXPECT_FALSE(samePerson(QStringLiteral("ama12345678@example.org"), QStringLiteral("12345678")));
    EXPECT_FALSE(samePerson(QStringLiteral("BANK"), QString()));
    EXPECT_FALSE(samePerson(QString(), QString()));
    // A name with a number in it is a name.
    EXPECT_FALSE(samePerson(QStringLiteral("BANK24"), QStringLiteral("INFO24")));
    EXPECT_FALSE(samePerson(QStringLiteral("BANK24"), QStringLiteral("24")));
    EXPECT_TRUE(samePerson(QStringLiteral("Bank24"), QStringLiteral("BANK24")));
}

TEST(MessageLogic, WhoAConversationIsWith)
{
    EXPECT_EQ(titleOf(json(R"({"p": [{"name": "Ana", "number": "1"}, {"name": "", "number": "+33 6 12"}]})").value(QLatin1String("p")).toArray()), QStringLiteral("Ana, +33 6 12"));
    EXPECT_EQ(titleOf(json(R"({"p": [{"name": "A"}, {"name": "B"}, {"name": "C"}, {"name": "D"}, {"name": "E"}, {"name": "A"}]})").value(QLatin1String("p")).toArray()).section(QLatin1Char(' '), 0, 3),
              QStringLiteral("A, B, C, D"));
    // A name never turns the line around it.
    EXPECT_EQ(titleOf(json(R"({"p": [{"name": "Ana\u202e\u2067 B"}]})").value(QLatin1String("p")).toArray()), QStringLiteral("Ana B"));
}

TEST(MessageLogic, Times)
{
    EXPECT_EQ(shortTime(at(0, 9, 5), now(), kLocale), QStringLiteral("09:05"));
    EXPECT_EQ(shortTime(at(1, 23, 59), now(), kLocale), QStringLiteral("Yesterday"));
    EXPECT_EQ(shortTime(at(3, 9, 5), now(), kLocale), QStringLiteral("mer."));
    EXPECT_EQ(shortTime(at(20, 9, 5), now(), kLocale), QStringLiteral("06/12/2026"));
    // A phone a little ahead of this computer.
    EXPECT_EQ(shortTime(at(-1, 0, 1), now(), kLocale), QStringLiteral("00:01"));
    EXPECT_EQ(dayTitle(at(0, 0, 0), now(), kLocale), QStringLiteral("Today"));
    EXPECT_EQ(dayTitle(at(3, 0, 0), now(), kLocale), QStringLiteral("mercredi"));
}

TEST(MessageLogic, Conversations)
{
    const QJsonObject answer = json(QStringLiteral(R"({"state": "ready", "threads": [
        {"thread": 9007199254740993, "people": [{"name": "Ana", "number": "+33 6 12 34 56 78"}], "date": %1, "text": "See\nyou", "files": 0, "state": "received", "read": false},
        {"thread": 2, "people": [{"name": "", "number": "3631"}], "date": %1, "text": "ok", "files": 0, "state": "sent", "read": true},
        {"thread": 3, "people": [{"name": "Bo"}], "date": %1, "text": "", "files": 1, "state": "received", "read": true},
        {"thread": 4, "people": [{"name": "Cy"}], "date": %1, "text": "no", "files": 0, "state": "failed", "read": true},
        {"thread": 5, "people": [], "date": %1, "text": "nobody", "files": 0, "state": "received", "read": true}]})").arg(at(0, 9, 5)).toUtf8());
    const QVariantList rows = threadRows(answer, {}, now(), kLocale);
    EXPECT_EQ(of(rows, "thread"), (QStringList{QStringLiteral("9007199254740993"), QStringLiteral("2"), QStringLiteral("3"), QStringLiteral("4")})) << "whole, though a JavaScript number is not";
    EXPECT_EQ(of(rows, "title"), (QStringList{QStringLiteral("Ana"), QStringLiteral("3631"), QStringLiteral("Bo"), QStringLiteral("Cy")}));
    EXPECT_EQ(of(rows, "text").mid(0, 2), (QStringList{QStringLiteral("See you"), QStringLiteral("You: ok")}));
    EXPECT_EQ(of(rows, "text").at(2), QStringLiteral("1 attachment")) << "a picture without words";
    EXPECT_EQ(of(rows, "text").at(3), QStringLiteral("Not sent: no"));
    EXPECT_FALSE(rows.first().toMap().value(QStringLiteral("read")).toBool());
    // By name, by the words, by the number as anyone writes it.
    EXPECT_EQ(of(threadRows(answer, QStringLiteral(" ana"), now(), kLocale), "title"), QStringList{QStringLiteral("Ana")});
    EXPECT_EQ(of(threadRows(answer, QStringLiteral("SEE"), now(), kLocale), "title"), QStringList{QStringLiteral("Ana")});
    EXPECT_EQ(of(threadRows(answer, QStringLiteral("612-34"), now(), kLocale), "title"), QStringList{QStringLiteral("Ana")});
    EXPECT_TRUE(threadRows(answer, QStringLiteral("zz"), now(), kLocale).isEmpty());
}

TEST(MessageLogic, AThread)
{
    const QByteArray png = QByteArray::fromHex("89504e470d0a1a0a").toBase64(), html = QByteArray("<svg onload=x>").toBase64();
    const QJsonObject answer = json(QStringLiteral(R"({"thread": 1, "messages": [
        {"number": 1, "date": %1, "text": "hello", "state": "received", "parts": []},
        {"number": 2, "date": %2, "text": "one", "state": "sent", "parts": []},
        {"number": 3, "date": %3, "text": "two", "state": "sent", "parts": []},
        {"number": 4, "date": %4, "text": "later", "state": "sent", "parts": [
            {"part": 9007199254740993, "file": "PART_1", "mime": "image/png", "thumbnail": "%5"}, {"part": 2, "file": "PART_2", "mime": "text/html", "thumbnail": "%6"}]}]})")
                                        .arg(at(1, 9, 0)).arg(at(0, 9, 0)).arg(at(0, 9, 2)).arg(at(0, 9, 20)).arg(QString::fromLatin1(png), QString::fromLatin1(html)).toUtf8());
    Pending p;
    p.key = 7;
    p.text = QStringLiteral("new");
    p.date = at(0, 14, 29);
    const QVariantList rows = messageRows(answer, {p}, now(), kLocale);
    EXPECT_EQ(of(rows, "text"), (QStringList{QStringLiteral("new"), QStringLiteral("later"), QStringLiteral("two"), QStringLiteral("one"), QStringLiteral("hello")})) << "the newest first";
    EXPECT_EQ(of(rows, "day"), (QStringList{QString(), QString(), QString(), QStringLiteral("Today"), QStringLiteral("Yesterday")}));
    EXPECT_EQ(of(rows, "first"), (QStringList{QStringLiteral("true"), QStringLiteral("true"), QStringLiteral("false"), QStringLiteral("true"), QStringLiteral("true")})) << "runs of five minutes";
    EXPECT_EQ(of(rows, "mine").last(), QStringLiteral("false"));
    EXPECT_EQ(rows.first().toMap().value(QStringLiteral("pending")).toInt(), 7);
    EXPECT_EQ(of(rows, "state").first(), QStringLiteral("sending"));
    const QVariantList parts = rows.at(1).toMap().value(QStringLiteral("parts")).toList();
    EXPECT_EQ(of(parts, "part").first(), QStringLiteral("9007199254740993"));
    EXPECT_EQ(of(parts, "kind"), (QStringList{QStringLiteral("image"), QStringLiteral("other")}));
    EXPECT_TRUE(of(parts, "picture").first().startsWith(QStringLiteral("data:image/png;base64,")));
    EXPECT_TRUE(of(parts, "picture").last().isEmpty()) << "only a picture is given to a decoder";
}

TEST(MessageLogic, AGroupSaysWhoWrites)
{
    const QVariantList rows = messageRows(json(QStringLiteral(R"({"messages": [
        {"number": 1, "date": %1, "text": "a", "state": "received", "from": "Ana"}, {"number": 2, "date": %1, "text": "b", "state": "received", "from": "Bo"},
        {"number": 3, "date": %1, "text": "c", "state": "received", "from": "Bo"}]})").arg(at(0, 9, 0)).toUtf8()), {}, now(), kLocale);
    EXPECT_EQ(of(rows, "from"), (QStringList{QStringLiteral("Bo"), QStringLiteral("Bo"), QStringLiteral("Ana")}));
    EXPECT_EQ(of(rows, "first"), (QStringList{QStringLiteral("false"), QStringLiteral("true"), QStringLiteral("true")}));
}

TEST(MessageLogic, ASentMessageComesBack)
{
    Pending p;
    p.phone = QStringLiteral("p1");
    p.thread = 5;
    p.text = QStringLiteral("ok ");
    p.newest = 1000;
    p.handed = true;
    const auto arrived = [&p](const char *message, const char *phone = "p1", qint64 thread = 5) {
        QList<Pending> list{p};
        settle(list, QLatin1String(phone), thread, json(QByteArray(R"({"messages": [)") + message + "]}").value(QLatin1String("messages")).toArray());
        return list.isEmpty();
    };
    EXPECT_FALSE(arrived(R"({"number": 1, "date": 900, "text": "ok", "state": "sent"})")) << "an older one with the same words";
    EXPECT_FALSE(arrived(R"({"number": 2, "date": 1100, "text": "ok", "state": "received"})"));
    EXPECT_FALSE(arrived(R"({"number": 2, "date": 1100, "text": "ko", "state": "sent"})"));
    const char *own = R"({"number": 2, "date": 1100, "text": "ok", "state": "sending"})";
    EXPECT_TRUE(arrived(own));
    EXPECT_FALSE(arrived(own, "p2"));
    EXPECT_FALSE(arrived(own, "p1", 6));
    p.state = Pending::State::Unconfirmed;
    EXPECT_TRUE(arrived(own));
    p.state = Pending::State::Failed;
    EXPECT_FALSE(arrived(own)) << "it did not leave: this is another one";
    p.state = Pending::State::Sending;
    p.handed = false;
    EXPECT_FALSE(arrived(own)) << "nor has this one yet";
}

TEST(MessageLogic, EachMessageGivenBackIsOne)
{
    const auto one = [](int key, qint64 newest) {
        Pending p;
        p.key = key;
        p.phone = QStringLiteral("p1");
        p.thread = 5;
        p.text = QStringLiteral("ok");
        p.newest = newest;
        p.handed = true;
        return p;
    };
    const auto given = [](std::initializer_list<int> dates) {
        QJsonArray list;
        for (const int date : dates)
            list.append(QJsonObject{{QStringLiteral("date"), date}, {QStringLiteral("text"), QStringLiteral("ok")}, {QStringLiteral("state"), QStringLiteral("sent")}});
        return list;
    };
    const auto states = [](const QList<Pending> &list) {
        QStringList out;
        for (const Pending &p : list)
            out.append(QStringLiteral("%1 %2").arg(p.key).arg(p.state == Pending::State::Given ? QStringLiteral("given") : p.state == Pending::State::Failed ? QStringLiteral("failed") : QStringLiteral("waits")));
        return out;
    };
    const QString phone = QStringLiteral("p1");
    QList<Pending> list{one(1, 1000), one(2, 1000), one(3, 1100)};
    settle(list, phone, 5, given({1100}));
    EXPECT_EQ(states(list), (QStringList{QStringLiteral("1 given"), QStringLiteral("2 waits"), QStringLiteral("3 waits")})) << "the oldest first";
    settle(list, phone, 5, given({1100}));
    EXPECT_EQ(states(list).at(1), QStringLiteral("2 waits")) << "the same one again";
    settle(list, phone, 5, given({1101}));
    EXPECT_EQ(states(list).at(1), QStringLiteral("2 waits")) << "the same one, by the phone's own clock";
    // The second fails: what comes is the third.
    list[1].state = Pending::State::Failed;
    settle(list, phone, 5, given({1100, 1200}));
    EXPECT_EQ(states(list), (QStringList{QStringLiteral("1 given"), QStringLiteral("2 failed"), QStringLiteral("3 given")}));
    // It is sent again, and takes neither of the two others.
    list[1].state = Pending::State::Sending;
    settle(list, phone, 5, given({1100, 1200}));
    EXPECT_EQ(states(list).at(1), QStringLiteral("2 waits"));
    settle(list, phone, 5, given({1100, 1200, 1200}));
    EXPECT_TRUE(list.isEmpty()) << "all are the phone's now";
}

TEST(MessageLogic, WhomToWriteTo)
{
    const QJsonArray people = json(R"({"p": [{"name": "Ana", "number": "+33 6 12 34 56 78"}, {"name": "Ana", "number": "3631"}, {"name": "Bo", "number": "06 99"}]})").value(QLatin1String("p")).toArray();
    EXPECT_EQ(of(suggestions(people, QStringLiteral("an"), 8), "number").size(), 2);
    EXPECT_EQ(of(suggestions(people, QStringLiteral("an"), 1), "number").size(), 1);
    EXPECT_EQ(of(suggestions(people, QStringLiteral("0699"), 8), "name"), QStringList{QStringLiteral("Bo")});
    EXPECT_EQ(of(suggestions(people, QStringLiteral("0612"), 8), "number"), QStringList{QStringLiteral("+33 6 12 34 56 78")}) << "as it is dialled in its country";
    EXPECT_TRUE(suggestions(people, QStringLiteral(" "), 8).isEmpty());
    EXPECT_EQ(numberOf(people, QStringLiteral("bo"), false), QStringLiteral("06 99"));
    EXPECT_EQ(numberOf(people, QStringLiteral("ana"), false), QString()) << "two numbers: which one?";
    EXPECT_EQ(numberOf(people, QStringLiteral(" +33 (0)6-12.34 "), false), QStringLiteral("+33 (0)6-12.34"));
    EXPECT_EQ(numberOf(people, QStringLiteral("6"), false), QString());
    EXPECT_EQ(numberOf(people, QStringLiteral("nobody"), false), QString());
    // Only a phone that writes to e-mail addresses takes one.
    EXPECT_EQ(numberOf(people, QStringLiteral(" ama@example.org "), true), QStringLiteral("ama@example.org"));
    EXPECT_EQ(numberOf(people, QStringLiteral("ama@example.org"), false), QString());
    EXPECT_EQ(numberOf(people, QStringLiteral("ama@example"), true), QString());
    const QJsonArray mail{QJsonObject{{QStringLiteral("name"), QStringLiteral("Ama")}, {QStringLiteral("number"), QStringLiteral("a.mensah99@example.org")}}};
    EXPECT_EQ(suggestions(mail, QStringLiteral("mensah"), 8).size(), 1);
    EXPECT_EQ(suggestions(mail, QStringLiteral("99"), 8).size(), 1);
    EXPECT_TRUE(suggestions(mail, QStringLiteral("0699"), 8).isEmpty());
}

TEST(RowModel, ReplacesRowByRow)
{
    const auto row = [](const QString &key, int value) { return QVariant(QVariantMap{{QStringLiteral("key"), key}, {QStringLiteral("value"), value}}); };
    RowModel model;
    QStringList told;
    QObject::connect(&model, &QAbstractItemModel::rowsInserted, &model, [&](const QModelIndex &, int a, int b) { told.append(QStringLiteral("+%1-%2").arg(a).arg(b)); });
    QObject::connect(&model, &QAbstractItemModel::rowsRemoved, &model, [&](const QModelIndex &, int a, int b) { told.append(QStringLiteral("-%1-%2").arg(a).arg(b)); });
    QObject::connect(&model, &QAbstractItemModel::rowsMoved, &model, [&](const QModelIndex &, int a, int, const QModelIndex &, int to) { told.append(QStringLiteral("%1>%2").arg(a).arg(to)); });
    QObject::connect(&model, &QAbstractItemModel::dataChanged, &model, [&](const QModelIndex &a) { told.append(QStringLiteral("~%1").arg(a.row())); });
    model.setRows({row(QStringLiteral("a"), 1), row(QStringLiteral("b"), 1), row(QStringLiteral("c"), 1)});
    told.clear();
    // c is said again and comes first, b goes, d is new.
    const QVariantList next{row(QStringLiteral("c"), 2), row(QStringLiteral("a"), 1), row(QStringLiteral("d"), 1)};
    model.setRows(next);
    EXPECT_EQ(told, (QStringList{QStringLiteral("-1-1"), QStringLiteral("1>0"), QStringLiteral("~0"), QStringLiteral("+2-2")}));
    EXPECT_EQ(model.count(), 3);
    EXPECT_EQ(model.indexOf(QStringLiteral("d")), 2);
    EXPECT_EQ(model.at(0).value(QStringLiteral("value")).toInt(), 2);
    told.clear();
    model.setRows(next);
    EXPECT_TRUE(told.isEmpty()) << "the same rows say nothing";
}
