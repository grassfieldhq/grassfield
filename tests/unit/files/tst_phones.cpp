// Phones, tablets and players among the places of the sidebar (R-6.13.11; docs/specs/files.md, "Phones"): phonelogic.h, phones.h,
// PlacesModel and FolderModel. No phone is plugged into a test: Solid reads them from a file (SOLID_FAKEHW), as its own tests do.
#include "phones.h"

#include "foldermodel.h"
#include "placesmodel.h"

#include <gtest/gtest.h>

#include <QDir>
#include <QElapsedTimer>
#include <QEventLoop>
#include <QFile>
#include <QTemporaryDir>
#include <QTimer>

#include <KCoreDirLister>
#include <KIO/Global>
#include <KProtocolInfo>

#include <functional>

using namespace PhoneLogic;

namespace
{
bool waitFor(const std::function<bool()> &condition, int ms = 5000)
{
    QElapsedTimer clock;
    clock.start();
    while (!condition()) {
        if (clock.elapsed() > ms)
            return false;
        QEventLoop loop;
        QTimer::singleShot(10, &loop, &QEventLoop::quit);
        loop.exec();
    }
    return true;
}

const QString kUdi = QStringLiteral("/org/kde/solid/udev/sys/devices/pci0000:00/0000:00:14.0/usb1/1-2");

Phone pixel()
{
    return {kUdi, QStringLiteral("Pixel 7"), QStringLiteral("multimedia-player"), QUrl(QStringLiteral("mtp:udi=") + kUdi)};
}

Phone numbered()
{
    return {QStringLiteral("/org/kde/solid/imobile/00008101-000a1b2c3d4e001e"), QStringLiteral("Téléphone d’Awa"), QStringLiteral("phone"),
            QUrl(QStringLiteral("afc://00008101-000a1b2c3d4e001e/"))};
}

int rowOf(const PlacesModel &places, const QString &udi)
{
    for (int r = 0; r < places.rowCount(); ++r) {
        if (places.data(places.index(r), PlacesModel::UdiRole).toString() == udi)
            return r;
    }
    return -1;
}

struct Reader {
    Reader(const QString &program, const QStringList &arguments, int deadlineMs) { Phones::setReaderForTests(program, arguments, deadlineMs); }
    ~Reader() { Phones::setReaderForTests({}, {}, 0); }
};
} // namespace

TEST(PhoneLogic, OnlyADeviceWhoseFilesKioReadsHasAnAddress)
{
    EXPECT_EQ(address({QStringLiteral("mtp")}, kUdi, QString()), QUrl(QStringLiteral("mtp:udi=") + kUdi));
    EXPECT_EQ(address({QStringLiteral("afc")}, QStringLiteral("/x"), QStringLiteral("00008101-000a1b")), QUrl(QStringLiteral("afc://00008101-000a1b/")));
    EXPECT_FALSE(address({QStringLiteral("storage")}, kUdi, QString()).isValid()); // a disk: it is a volume
    EXPECT_FALSE(address({}, kUdi, QString()).isValid());
    EXPECT_FALSE(address({QStringLiteral("afc")}, QStringLiteral("/x"), QString()).isValid());
}

TEST(PhoneLogic, AnAddressSaysWhichDeviceItIsOn)
{
    EXPECT_EQ(root(QUrl("mtp:/Pixel 7/Internal storage/DCIM")), QUrl("mtp:/Pixel 7"));
    EXPECT_EQ(root(QUrl("mtp:/Pixel 7/")), QUrl("mtp:/Pixel 7"));
    EXPECT_EQ(root(QUrl("afc://0000a/DCIM/100")), QUrl("afc://0000a/"));
    EXPECT_FALSE(root(QUrl("mtp:/")).isValid());
    EXPECT_FALSE(root(QUrl("sftp://host/a")).isValid());
    EXPECT_EQ(udiOf(pixel().url), kUdi);
    EXPECT_EQ(udiOf(QUrl(pixel().url.toString() + QLatin1Char('/'))), kUdi);
    EXPECT_EQ(udiOf(QUrl("mtp:/Pixel 7")), QString());
    EXPECT_EQ(root(pixel().url), pixel().url);
}

// The path bar and the title name the device: never its number, its udi or the name of a protocol.
TEST(PhoneLogic, ThePathStartsAtTheDevice)
{
    setNames({pixel(), numbered()});
    const auto labels = [](const QUrl &url) {
        QStringList out;
        for (const FileLogic::Segment &s : segments(url))
            out.append(s.label);
        return out;
    };
    EXPECT_EQ(labels(pixel().url), QStringList{QStringLiteral("Pixel 7")});
    EXPECT_EQ(labels(QUrl("mtp:/Awa 100%25/Internal storage/DCIM")), (QStringList{QStringLiteral("Awa 100%"), QStringLiteral("Internal storage"), QStringLiteral("DCIM")}));
    EXPECT_EQ(segments(QUrl("mtp:/Awa 100%25/Internal storage/DCIM")).at(1).url, QUrl("mtp:/Awa 100%25/Internal storage"));
    EXPECT_EQ(labels(numbered().url), QStringList{QStringLiteral("Téléphone d’Awa")});
    EXPECT_EQ(labels(QUrl("afc://00008101-000a1b2c3d4e001e/DCIM/100")), (QStringList{QStringLiteral("Téléphone d’Awa"), QStringLiteral("DCIM"), QStringLiteral("100")}));
    EXPECT_EQ(segments(QUrl("afc://00008101-000a1b2c3d4e001e/DCIM/100")).at(1).url, QUrl("afc://00008101-000a1b2c3d4e001e/DCIM"));
    EXPECT_EQ(labels(QUrl("afc://ffff/")), QStringList{QStringLiteral("Device")}) << "a device that is not in the list has no name to show";
    EXPECT_TRUE(segments(QUrl("sftp://host/a")).isEmpty());
    setNames({});
}

TEST(PhoneLogic, ALockedOrUnpluggedDeviceSaysWhatToDo)
{
    const QString said = trouble(KIO::ERR_WORKER_DEFINED, QUrl("mtp:/Pixel 7"));
    EXPECT_FALSE(said.isEmpty());
    // Each worker has its own way to say it: "can't enter" for a phone unplugged, "no such file" for one that never answered.
    EXPECT_EQ(trouble(KIO::ERR_CANNOT_ENTER_DIRECTORY, QUrl("mtp:/Pixel 7/Internal storage/DCIM")), said);
    EXPECT_EQ(trouble(KIO::ERR_DOES_NOT_EXIST, pixel().url), said);
    EXPECT_EQ(trouble(KIO::ERR_ACCESS_DENIED, QUrl("afc://ffff/")), said);
    // Unplugged, some of its folders "do not exist"; plugged in, one that is gone is gone. A server is no phone.
    EXPECT_EQ(trouble(KIO::ERR_DOES_NOT_EXIST, QUrl("mtp:/Pixel 7/Internal storage/Old")), said);
    Phone opened = pixel();
    opened.url = QUrl("mtp:/Pixel 7");
    setNames({opened});
    EXPECT_EQ(trouble(KIO::ERR_DOES_NOT_EXIST, QUrl("mtp:/Pixel 7/Internal storage/Old")), QString());
    setNames({});
    EXPECT_EQ(trouble(KIO::ERR_CANNOT_ENTER_DIRECTORY, QUrl("sftp://host/a")), QString());
    EXPECT_EQ(trouble(KIO::ERR_USER_CANCELED, QUrl("mtp:/Pixel 7")), QString());
}

TEST(PhoneLogic, TheListComesBackAsItWasWritten)
{
    const QList<Phone> phones{pixel(), numbered()};
    EXPECT_EQ(read(write(phones)), phones);
    EXPECT_TRUE(read("not json").isEmpty());
    EXPECT_TRUE(read(QByteArray()).isEmpty());
    // What is no phone stays out, whatever wrote it.
    EXPECT_TRUE(read(R"([{"udi":"a","name":"n","url":"file:///etc"},{"udi":"","name":"n","url":"mtp:udi=/a"},{"udi":"b","name":"n","url":"mtp:/"}])").isEmpty());
    const QList<Phone> odd = read(R"([{"udi":"a","name":"  ","url":"mtp:udi=/a"},{"udi":"b","name":"two\nlines","url":"mtp:udi=/b"}])");
    ASSERT_EQ(odd.size(), 2);
    EXPECT_EQ(odd[0].name, QStringLiteral("Device"));
    EXPECT_EQ(odd[1].name, QStringLiteral("two lines"));
    EXPECT_EQ(read(write(QList<Phone>(100, pixel()))).size(), kMostPhones);
}

// The child, for real: Solid's devices from a file, one phone among a disk and a player that no worker opens.
TEST(PhonesTest, TheChildListsThePhonesPluggedIn)
{
    if (!KProtocolInfo::isKnownProtocol(QStringLiteral("mtp")))
        GTEST_SKIP() << "kio-extras is not installed";
    QTemporaryDir dir;
    QFile machine(dir.filePath(QStringLiteral("machine.xml")));
    ASSERT_TRUE(machine.open(QIODevice::WriteOnly));
    machine.write(R"(<!DOCTYPE FAKEHW><machine>
<device udi="/org/kde/solid/fakehw/computer"><property key="name">Computer</property></device>
<device udi="/org/kde/solid/fakehw/phone"><property key="name">Fairphone 5</property><property key="parent">/org/kde/solid/fakehw/computer</property>
 <property key="interfaces">PortableMediaPlayer</property><property key="supportedProtocols">mtp</property></device>
<device udi="/org/kde/solid/fakehw/player"><property key="name">Old player</property><property key="parent">/org/kde/solid/fakehw/computer</property>
 <property key="interfaces">PortableMediaPlayer</property><property key="supportedProtocols">storage</property></device>
</machine>)");
    machine.close();
    qputenv("SOLID_FAKEHW", QFile::encodeName(machine.fileName()));
    Phones phones;
    int changes = 0;
    QObject::connect(&phones, &Phones::changed, &phones, [&changes] { ++changes; });
    phones.follow();
    EXPECT_TRUE(phones.list().isEmpty()) << "nothing waits for it";
    EXPECT_TRUE(waitFor([&] { return changes > 0; }, 20000));
    qunsetenv("SOLID_FAKEHW");
    ASSERT_EQ(phones.list().size(), 1);
    EXPECT_EQ(phones.list().constFirst().name, QStringLiteral("Fairphone 5"));
    EXPECT_EQ(phones.list().constFirst().url, QUrl("mtp:udi=/org/kde/solid/fakehw/phone"));
}

// A phone that hangs: the child is given up, what was known stays.
TEST(PhonesTest, APhoneThatHangsIsGivenUp)
{
    Phones phones;
    {
        const Reader answers(QStringLiteral("/bin/sh"), {QStringLiteral("-c"), QStringLiteral("printf '%s' \"$1\""), QStringLiteral("sh"), QString::fromUtf8(write({pixel()}))}, 5000);
        phones.follow();
        ASSERT_TRUE(waitFor([&] { return phones.list().size() == 1; }));
    }
    const Reader hangs(QStringLiteral("/bin/sh"), {QStringLiteral("-c"), QStringLiteral("printf '[]'; exec sleep 60")}, 200);
    bool changed = false;
    QObject::connect(&phones, &Phones::changed, &phones, [&changed] { changed = true; });
    phones.follow();
    EXPECT_FALSE(waitFor([&] { return changed; }, 600));
    EXPECT_EQ(phones.list().size(), 1);
    // And it is asked again the next time.
    const Reader empty(QStringLiteral("/bin/sh"), {QStringLiteral("-c"), QStringLiteral("printf '[]'")}, 5000);
    phones.follow();
    EXPECT_TRUE(waitFor([&] { return changed; }));
    EXPECT_TRUE(phones.list().isEmpty());
}

TEST(PhonesTest, APhoneIsAPlaceUntilItLeaves)
{
    PlacesModel places;
    QList<QList<QUrl>> told;
    QObject::connect(&places, &PlacesModel::phonesChanged, &places, [&told](const QList<QUrl> &gone) { told.append(gone); });
    places.setPhones({pixel(), numbered()});
    ASSERT_EQ(told.size(), 1);
    EXPECT_TRUE(told.constLast().isEmpty());
    const int row = rowOf(places, kUdi);
    ASSERT_GE(row, 0);
    const auto role = [&](int r, int which) { return places.data(places.index(r), which); };
    EXPECT_EQ(role(row, PlacesModel::SectionRole).toString(), QStringLiteral("locations"));
    EXPECT_EQ(role(row, PlacesModel::KindRole).toString(), QStringLiteral("phone"));
    EXPECT_EQ(role(row, PlacesModel::NameRole).toString(), QStringLiteral("Pixel 7"));
    EXPECT_EQ(role(row, PlacesModel::IconNameRole).toString(), QStringLiteral("phone"));
    EXPECT_TRUE(role(row, PlacesModel::MountedRole).toBool());
    EXPECT_FALSE(role(row, PlacesModel::EjectableRole).toBool());
    EXPECT_FALSE(role(row, PlacesModel::UnmountableRole).toBool());
    EXPECT_EQ(places.rowForUrl(pixel().url), row);

    // Opened, it says the name its owner gave it: the place has it, and is the one that shows where the window is.
    places.phoneSentTo(pixel().url, QUrl("mtp:/Awa"));
    const int named = rowOf(places, kUdi);
    EXPECT_EQ(role(named, PlacesModel::NameRole).toString(), QStringLiteral("Awa"));
    EXPECT_EQ(places.rowForUrl(QUrl("mtp:/Awa")), named);
    // The list read again (another device came) does not take it back.
    places.setPhones({pixel()});
    EXPECT_EQ(role(rowOf(places, kUdi), PlacesModel::NameRole).toString(), QStringLiteral("Awa"));
    EXPECT_EQ(told.constLast(), QList<QUrl>{numbered().url});
    // A server's redirection is not a phone's.
    places.phoneSentTo(QUrl("smb://host"), QUrl("smb://host/"));

    places.setPhones({});
    EXPECT_EQ(rowOf(places, kUdi), -1);
    EXPECT_EQ(told.constLast(), QList<QUrl>{QUrl("mtp:/Awa")});
}

// R-6.13.3: a phone that can't be read says so and what to do, with a way to ask again; before, it said that the person has no permission.
TEST(PhonesTest, AFolderOfAPhoneThatIsNotThereSaysSo)
{
    if (!KProtocolInfo::isKnownProtocol(QStringLiteral("mtp")))
        GTEST_SKIP() << "kio-extras is not installed";
    FolderModel model;
    model.setUrl(QUrl("mtp:/Nobody’s phone/Internal storage"));
    ASSERT_TRUE(waitFor([&] { return !model.error().isEmpty(); }, 30000));
    EXPECT_EQ(model.error(), trouble(KIO::ERR_CANNOT_ENTER_DIRECTORY, QUrl("mtp:/x")));
    EXPECT_TRUE(model.errorRetries());
    EXPECT_EQ(model.title(), QStringLiteral("Internal storage"));
}

// R-6.13.3: closing the question of a server (its password, whether it is the right one) left "This folder is empty.", then brought the
// question back every ten seconds. KIO reports it as a listing that was stopped, with no error: the lister's own signals stand for a server.
TEST(PhonesTest, AConnectionGivenUpIsNotAnEmptyFolder)
{
    QTemporaryDir dir;
    FolderModel model;
    QList<QPair<QUrl, QUrl>> sent;
    QObject::connect(&model, &FolderModel::sentTo, &model, [&sent](const QUrl &from, const QUrl &to) { sent.append({from, to}); });
    model.setUrl(QUrl::fromLocalFile(dir.path()));
    auto *lister = model.findChild<KCoreDirLister *>();
    ASSERT_NE(lister, nullptr);
    emit lister->canceled();
    EXPECT_EQ(model.error(), QString()) << "a folder of this computer asks nothing";
    const QUrl local = model.url();
    emit lister->redirection(local, QUrl("sftp://host/Films"));
    ASSERT_EQ(sent.size(), 1);
    EXPECT_EQ(sent[0].first, local);
    EXPECT_EQ(sent[0].second, QUrl("sftp://host/Films"));
    emit lister->canceled();
    EXPECT_EQ(model.error(), QStringLiteral("The connection was cancelled."));
    EXPECT_EQ(model.errorDetail(), QString());
    EXPECT_TRUE(model.errorRetries());
    // Asked again, it is one more try: nothing is said until it ends.
    emit lister->started(model.url());
    EXPECT_EQ(model.error(), QString());
    EXPECT_FALSE(model.errorRetries());
    // A folder that was listed and whose refresh stops is as it was.
    emit lister->completed();
    emit lister->canceled();
    EXPECT_EQ(model.error(), QString());
}
