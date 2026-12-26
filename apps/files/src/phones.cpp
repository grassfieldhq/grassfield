#include "phones.h"

#include <QCoreApplication>
#include <QDebug>
#include <QProcess>

#include <KProtocolInfo>
#include <Solid/Device>
#include <Solid/DeviceNotifier>
#include <Solid/PortableMediaPlayer>

#include <cstdio>
#include <cstring>

namespace
{
constexpr const char *kChild = "--list-phones";
// A phone that is plugged in comes as several devices at once.
constexpr int kSoonMs = 300;
constexpr qint64 kMostBytes = 64 * 1024;

QString g_program;
QStringList g_arguments;
int g_deadlineMs = 0;
} // namespace

bool Phones::isChildInvocation(int argc, char **argv)
{
    return argc == 2 && std::strcmp(argv[1], kChild) == 0;
}

int Phones::childMain(int argc, char **argv)
{
    QCoreApplication app(argc, argv);
    QList<PhoneLogic::Phone> out;
    const QList<Solid::Device> devices = Solid::Device::listFromType(Solid::DeviceInterface::PortableMediaPlayer);
    for (const Solid::Device &device : devices) {
        const auto *player = device.as<Solid::PortableMediaPlayer>();
        if (!player)
            continue;
        PhoneLogic::Phone phone;
        phone.udi = device.udi();
        phone.url = PhoneLogic::address(player->supportedProtocols(), phone.udi, player->driverHandle(QStringLiteral("usbmux")).toString());
        // Nothing here could open it.
        if (!phone.url.isValid() || !KProtocolInfo::isKnownProtocol(phone.url.scheme()))
            continue;
        phone.name = device.description().isEmpty() ? device.product() : device.description();
        phone.icon = device.icon();
        out.append(phone);
    }
    const QByteArray json = PhoneLogic::write(out);
    std::fwrite(json.constData(), 1, size_t(json.size()), stdout);
    std::fflush(stdout);
    return 0;
}

void Phones::setReaderForTests(const QString &program, const QStringList &arguments, int deadlineMs)
{
    g_program = program;
    g_arguments = arguments;
    g_deadlineMs = deadlineMs;
}

Phones::Phones(QObject *parent)
    : QObject(parent)
{
    m_soon.setSingleShot(true);
    m_soon.setInterval(kSoonMs);
    connect(&m_soon, &QTimer::timeout, this, &Phones::look);
    m_deadline.setSingleShot(true);
    connect(&m_deadline, &QTimer::timeout, this, [this] {
        qWarning("files: the phones could not be listed in time");
        if (m_child)
            m_child->kill();
    });
}

Phones::~Phones()
{
    if (!m_child)
        return;
    m_child->disconnect(this);
    m_child->kill();
    m_child->waitForFinished(kSoonMs);
}

void Phones::follow()
{
    if (!m_follows) {
        m_follows = true;
        // Disks are udisks' (the volumes), batteries UPower's: neither is a phone.
        const auto told = [this](const QString &udi) {
            if (!udi.startsWith(QLatin1String("/org/freedesktop/")))
                m_soon.start();
        };
        const auto *notifier = Solid::DeviceNotifier::instance();
        connect(notifier, &Solid::DeviceNotifier::deviceAdded, this, told);
        connect(notifier, &Solid::DeviceNotifier::deviceRemoved, this, told);
    }
    look();
}

void Phones::look()
{
    if (m_child) {
        m_again = true;
        return;
    }
    m_again = false;
    auto *child = new QProcess(this);
    m_child = child;
    QProcessEnvironment env = QProcessEnvironment::systemEnvironment();
    env.remove(QStringLiteral("WAYLAND_DISPLAY"));
    env.remove(QStringLiteral("DISPLAY"));
    child->setProcessEnvironment(env);
    child->setStandardInputFile(QProcess::nullDevice());
    child->setProcessChannelMode(QProcess::ForwardedErrorChannel);
    connect(child, &QProcess::finished, this, [this](int code, QProcess::ExitStatus status) { ended(status == QProcess::NormalExit && code == 0); });
    connect(child, &QProcess::errorOccurred, this, [this](QProcess::ProcessError error) {
        if (error == QProcess::FailedToStart)
            ended(false);
    });
    m_deadline.start(g_deadlineMs > 0 ? g_deadlineMs : kDeadlineMs);
    child->start(g_program.isEmpty() ? QCoreApplication::applicationFilePath() : g_program, g_program.isEmpty() ? QStringList{QLatin1String(kChild)} : g_arguments, QIODevice::ReadOnly);
}

void Phones::ended(bool answered)
{
    m_deadline.stop();
    QProcess *child = m_child;
    m_child = nullptr;
    // What was known stays when nothing could be learnt: a phone that hangs does not take the others off the list.
    if (answered && child) {
        const QList<PhoneLogic::Phone> list = PhoneLogic::read(child->read(kMostBytes));
        if (list != m_list) {
            m_list = list;
            emit changed();
        }
    }
    if (child)
        child->deleteLater();
    if (m_again)
        m_soon.start();
}
