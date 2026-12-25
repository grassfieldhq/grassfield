#include "accounts.h"

#include <QBuffer>
#include <QDebug>
#include <QCoreApplication>
#include <QDBusArgument>
#include <QDBusObjectPath>
#include <QDBusVariant>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QImage>
#include <QImageReader>
#include <QJsonArray>
#include <QLibrary>
#include <QRegularExpression>
#include <QSet>
#include <QTemporaryFile>

#include <cerrno>
#include <cstring>
#include <memory>
#include <vector>

#include <crypt.h>
#include <fcntl.h>
#include <grp.h>
#include <pwd.h>
#include <sys/stat.h>
#include <unistd.h>

// Settings > Users (Q-59, ADR-0077): see accounts.h. Security-sensitive (R12).
namespace grassfield::settings {

namespace {
constexpr int kReadMs = 3000;
constexpr int kPrivilegedMs = 120000; // AccountsService asks the polkit agent first: the person reads the dialog and types a password
constexpr int kMaxAccounts = 256;

const QString kAccounts = QStringLiteral("org.freedesktop.Accounts");
const QString kAccountsPath = QStringLiteral("/org/freedesktop/Accounts");
const QString kAccountsUser = QStringLiteral("org.freedesktop.Accounts.User");
const QString kProps = QStringLiteral("org.freedesktop.DBus.Properties");
const QString kLogin1 = QStringLiteral("org.freedesktop.login1");
const QString kLogin1Path = QStringLiteral("/org/freedesktop/login1");
const QString kLogin1Manager = QStringLiteral("org.freedesktop.login1.Manager");
const QString kIconDir = QStringLiteral("/var/lib/AccountsService/icons/");

// The account types of CreateUser and SetAccountType.
constexpr int kStandard = 0;
constexpr int kAdministrator = 1;

template<typename T>
T cast(const QVariant &v)
{
    if (v.metaType() == QMetaType::fromType<QDBusArgument>())
        return qdbus_cast<T>(qvariant_cast<QDBusArgument>(v));
    return qvariant_cast<T>(v);
}

QVariant unwrap(const QVariant &v)
{
    if (v.metaType() == QMetaType::fromType<QDBusVariant>())
        return qvariant_cast<QDBusVariant>(v).variant();
    return v;
}

// The bidirectional controls: ALM, LRM, RLM, the embeddings and overrides (LRE, RLE, PDF, LRO, RLO), the isolates (LRI,
// RLI, FSI, PDI). The joiners (ZWJ, ZWNJ) stay: names in Persian, the Indic scripts and emoji sequences need them.
const QRegularExpression &bidiControls()
{
    static const QRegularExpression re(QStringLiteral("[\\x{061C}\\x{200E}\\x{200F}\\x{202A}-\\x{202E}\\x{2066}-\\x{2069}]"));
    return re;
}

// A string a service gave, for showing: control characters and bidirectional controls dropped, at most 256 characters.
QString clean(const QVariant &v)
{
    QString t = unwrap(v).toString();
    // Control characters (C0, DEL and C1: NEL U+0085 among them) and the line and paragraph separators: a name never breaks the
    // row it is shown in (counter-review, INFO-5).
    t.remove(QRegularExpression(QStringLiteral("[\\x00-\\x1f\\x7f-\\x9f\\x{2028}\\x{2029}]")));
    // A name never reorders the text around it (an account could otherwise disguise its own name in a list).
    t.remove(bidiControls());
    return t.left(256);
}

QString fail(const QString &error)
{
    const QString r = reasonOf(error);
    return r.isEmpty() ? QCoreApplication::translate("SystemBus", "failed") : r;
}

bool isBool(const QVariant &v)
{
    return v.metaType() == QMetaType::fromType<bool>();
}

// A uid as the page passes it (QML numbers arrive as int or double): a whole number of 1 to 2^32 - 2.
bool toUid(const QVariant &v, quint64 *uid)
{
    const QMetaType t = v.metaType();
    if (t != QMetaType::fromType<int>() && t != QMetaType::fromType<uint>() && t != QMetaType::fromType<qlonglong>() && t != QMetaType::fromType<qulonglong>()
        && t != QMetaType::fromType<double>())
        return false;
    const double d = v.toDouble();
    if (!(d >= 1 && d <= 4294967294.0) || d != static_cast<double>(static_cast<quint64>(d)))
        return false;
    if (uid)
        *uid = static_cast<quint64>(d);
    return true;
}

bool isString(const QVariant &v)
{
    return v.metaType() == QMetaType::fromType<QString>();
}

// A login name as the system may already hold one (shown, never created: Settings creates only isLoginName's).
bool isShownLogin(const QString &name)
{
    static const QRegularExpression re(QRegularExpression::anchoredPattern(QStringLiteral("[A-Za-z0-9_][A-Za-z0-9_.-]{0,63}")));
    return re.match(name).hasMatch();
}

// logind's signed-in users: ListUsers a(uso), the uids. `ok` false when logind did not answer.
QSet<quint64> signedInUids(BusCaller &bus, bool *ok)
{
    QSet<quint64> out;
    const BusReply r = bus.call(kLogin1, kLogin1Path, kLogin1Manager, QStringLiteral("ListUsers"), {}, kReadMs);
    *ok = r.ok && !r.args.isEmpty();
    if (!*ok)
        return out;
    const QVariant v = r.args.first();
    if (v.metaType() == QMetaType::fromType<QDBusArgument>()) {
        const QDBusArgument arg = qvariant_cast<QDBusArgument>(v);
        arg.beginArray();
        while (!arg.atEnd()) {
            uint uid = 0;
            QString name;
            QDBusObjectPath path;
            arg.beginStructure();
            arg >> uid >> name >> path;
            arg.endStructure();
            out.insert(uid);
        }
        arg.endArray();
        return out;
    }
    // A canned answer: a list of [uid, name, path].
    for (const QVariant &row : v.toList()) {
        const QVariantList fields = row.toList();
        if (!fields.isEmpty())
            out.insert(fields.first().toULongLong());
    }
    return out;
}

struct Accounts {
    StateResult state;
    QHash<quint64, QString> paths; // uid -> AccountsService's object path
};

Accounts readAccounts(BusCaller &bus, quint64 selfUid, const std::function<bool(const QString &)> &pictureOk)
{
    Accounts a;
    const BusReply list = bus.call(kAccounts, kAccountsPath, kAccounts, QStringLiteral("ListCachedUsers"), {}, kReadMs);
    if (!list.ok || list.args.isEmpty()) {
        a.state.error = list.ok ? QCoreApplication::translate("SystemBus", "empty reply") : fail(list.error);
        return a;
    }
    const QList<QDBusObjectPath> paths = cast<QList<QDBusObjectPath>>(list.args.first());
    bool loginOk = false;
    const QSet<quint64> signedIn = signedInUids(bus, &loginOk);
    QJsonArray accounts;
    int admins = 0;
    for (const QDBusObjectPath &p : paths) {
        if (accounts.size() >= kMaxAccounts)
            break;
        const BusReply r = bus.call(kAccounts, p.path(), kProps, QStringLiteral("GetAll"), {kAccountsUser}, kReadMs);
        if (!r.ok || r.args.isEmpty())
            continue; // an account removed meanwhile
        const QVariantMap m = cast<QVariantMap>(r.args.first());
        const quint64 uid = unwrap(m.value(QStringLiteral("Uid"))).toULongLong();
        const QString login = clean(m.value(QStringLiteral("UserName")));
        if (uid == 0 || unwrap(m.value(QStringLiteral("SystemAccount"))).toBool() || !isShownLogin(login))
            continue;
        const bool admin = unwrap(m.value(QStringLiteral("AccountType"))).toInt() == kAdministrator;
        admins += admin ? 1 : 0;
        // Only the picture AccountsService keeps for this login (what the lock screen reads after ~/.face): never a path the
        // account's own files could point anywhere (its ~/.face default, a link).
        const QString icon = clean(m.value(QStringLiteral("IconFile")));
        const QString own = kIconDir + login;
        const QString picture = icon == own && pictureOk && pictureOk(own) ? own : QString();
        accounts.append(QJsonObject{{QStringLiteral("uid"), static_cast<double>(uid)},
                                    {QStringLiteral("name"), login},
                                    {QStringLiteral("fullName"), clean(m.value(QStringLiteral("RealName")))},
                                    {QStringLiteral("admin"), admin},
                                    {QStringLiteral("picture"), picture},
                                    {QStringLiteral("self"), uid == selfUid},
                                    {QStringLiteral("signedIn"), signedIn.contains(uid)},
                                    {QStringLiteral("locked"), unwrap(m.value(QStringLiteral("Locked"))).toBool()},
                                    {QStringLiteral("homed"), unwrap(m.value(QStringLiteral("UsesHomed"))).toBool()}});
        a.paths.insert(uid, p.path());
    }
    a.state.json = QJsonObject{{QStringLiteral("self"), static_cast<double>(selfUid)},
                               {QStringLiteral("accounts"), accounts},
                               {QStringLiteral("admins"), admins},
                               {QStringLiteral("signedInKnown"), loginOk}};
    a.state.ok = true;
    return a;
}

QJsonObject accountOf(const QJsonObject &state, quint64 uid)
{
    for (const QJsonValue &v : state.value(QStringLiteral("accounts")).toArray()) {
        const QJsonObject o = v.toObject();
        if (static_cast<quint64>(o.value(QStringLiteral("uid")).toDouble()) == uid)
            return o;
    }
    return {};
}

QString notListed()
{
    return QCoreApplication::translate("Accounts", "that account is not on this computer");
}

QString onlyAdmin()
{
    return QCoreApplication::translate("Accounts", "it is the only administrator account");
}

// One AccountsService call that may wait for the polkit dialog.
QString privileged(BusCaller &bus, const QString &path, const QString &iface, const QString &member, const QVariantList &args, BusReply *reply = nullptr)
{
    const BusReply r = bus.call(kAccounts, path, iface, member, args, kPrivilegedMs);
    if (reply)
        *reply = r;
    return r.ok ? QString() : fail(r.error);
}

// ---- The machine's side (systemAccountsHost).

bool systemNameTaken(const QString &login)
{
    const QByteArray name = login.toUtf8();
    std::vector<char> buf(16384);
    struct passwd pw {};
    struct passwd *pwOut = nullptr;
    if (getpwnam_r(name.constData(), &pw, buf.data(), buf.size(), &pwOut) == 0 && pwOut)
        return true;
    struct group gr {};
    struct group *grOut = nullptr;
    return getgrnam_r(name.constData(), &gr, buf.data(), buf.size(), &grOut) == 0 && grOut;
}

// libpwquality when it is installed (loaded at run time: not a dependency of Settings), with the system's own pwquality.conf;
// else at least kMinPassword characters.
constexpr int kMinPassword = 8;

QString systemPasswordProblem(const QString &password, const QString &login, QString *detail)
{
    using DefaultSettings = void *(*)();
    using FreeSettings = void (*)(void *);
    using ReadConfig = int (*)(void *, const char *, void **);
    using Check = int (*)(void *, const char *, const char *, const char *, void **);
    using StrError = const char *(*)(char *, size_t, int, void *);
    QLibrary lib(QStringLiteral("pwquality"), 1);
    const auto defaults = reinterpret_cast<DefaultSettings>(lib.resolve("pwquality_default_settings"));
    const auto freeSettings = reinterpret_cast<FreeSettings>(lib.resolve("pwquality_free_settings"));
    const auto readConfig = reinterpret_cast<ReadConfig>(lib.resolve("pwquality_read_config"));
    const auto check = reinterpret_cast<Check>(lib.resolve("pwquality_check"));
    const auto strError = reinterpret_cast<StrError>(lib.resolve("pwquality_strerror"));
    if (!defaults || !freeSettings || !readConfig || !check || !strError) {
        if (password.size() < kMinPassword)
            return QCoreApplication::translate("Accounts", "the password is too short: use at least %1 characters").arg(kMinPassword);
        return QString();
    }
    void *settings = defaults();
    if (!settings)
        return QString();
    readConfig(settings, nullptr, nullptr);
    void *aux = nullptr;
    QByteArray pw = password.toUtf8();
    const QByteArray user = login.toUtf8();
    const int score = check(settings, pw.constData(), nullptr, user.constData(), &aux);
    pw.fill('\0');
    QString problem;
    if (score < 0) {
        char buf[256] = {};
        const char *text = strError(buf, sizeof buf, score, aux);
        if (detail && text)
            *detail = QString::fromUtf8(text);
        problem = QCoreApplication::translate("Accounts", "the password is too easy to guess");
    }
    freeSettings(settings);
    return problem;
}

QString systemHash(const QString &password)
{
    // yescrypt, as login.defs' ENCRYPT_METHOD on Arch and Omarchy; libxcrypt's default prefix when it cannot.
    char setting[CRYPT_GENSALT_OUTPUT_SIZE] = {};
    if (!crypt_gensalt_rn("$y$", 0, nullptr, 0, setting, sizeof setting) && !crypt_gensalt_rn(nullptr, 0, nullptr, 0, setting, sizeof setting))
        return QString();
    auto data = std::make_unique<crypt_data>();
    std::memset(data.get(), 0, sizeof(crypt_data));
    QByteArray pw = password.toUtf8();
    const char *out = crypt_r(pw.constData(), setting, data.get());
    QString hash = out && out[0] != '*' ? QString::fromLatin1(out) : QString();
    pw.fill('\0');
    explicit_bzero(data.get(), sizeof(crypt_data));
    return hash;
}

bool systemPictureOk(const QString &path)
{
    struct stat st {};
    return ::lstat(QFile::encodeName(path).constData(), &st) == 0 && S_ISREG(st.st_mode) && st.st_size > 0 && st.st_size <= kMaxPictureBytes;
}

QString pictureDir()
{
    const QString runtime = qEnvironmentVariable("XDG_RUNTIME_DIR");
    return runtime.startsWith(QLatin1Char('/')) && QFileInfo(runtime).isDir() ? runtime : QDir::tempPath();
}

} // namespace

bool isLoginName(const QString &name)
{
    static const QRegularExpression re(QRegularExpression::anchoredPattern(QStringLiteral("[a-z_][a-z0-9_-]{0,31}")));
    return re.match(name).hasMatch();
}

bool isFullName(const QVariant &value)
{
    if (!isString(value))
        return false;
    const QString s = value.toString();
    if (s.trimmed().isEmpty() || s.size() > 128 || s.contains(QLatin1Char(':')) || s.contains(QLatin1Char(',')) || s.contains(bidiControls())
        || s.contains(QChar(0x2028)) || s.contains(QChar(0x2029)))
        return false;
    for (const QChar c : s)
        if (c.category() == QChar::Other_Control)
            return false;
    return true;
}

bool isAccountPassword(const QVariant &value)
{
    if (!isString(value))
        return false;
    const QString s = value.toString();
    return !s.isEmpty() && s.size() <= 512 && !s.contains(QChar(0)) && !s.contains(QLatin1Char('\n')) && !s.contains(QLatin1Char('\r'));
}

bool isAccountsReadCall(const QString &service, const QString &iface, const QString &member)
{
    if (service == kAccounts)
        return (iface == kProps && (member == QLatin1String("Get") || member == QLatin1String("GetAll")))
            || (iface == kAccounts
                && (member == QLatin1String("ListCachedUsers") || member == QLatin1String("FindUserById") || member == QLatin1String("FindUserByName")));
    if (service == kLogin1)
        return iface == kLogin1Manager && member == QLatin1String("ListUsers");
    return false;
}

StateResult accountsState(BusCaller &bus, quint64 selfUid, const std::function<bool(const QString &)> &pictureOk)
{
    return readAccounts(bus, selfUid, pictureOk).state;
}

QString removalProblem(const QJsonObject &state, quint64 uid)
{
    const QJsonObject a = accountOf(state, uid);
    if (a.isEmpty())
        return notListed();
    if (a.value(QStringLiteral("self")).toBool())
        return QCoreApplication::translate("Accounts", "it is the account you are using");
    if (!state.value(QStringLiteral("signedInKnown")).toBool())
        return QCoreApplication::translate("Accounts", "whether that person is logged in cannot be read");
    if (a.value(QStringLiteral("signedIn")).toBool())
        return QCoreApplication::translate("Accounts", "that person is logged in");
    if (a.value(QStringLiteral("admin")).toBool() && state.value(QStringLiteral("admins")).toInt() <= 1)
        return onlyAdmin();
    return QString();
}

QString demotionProblem(const QJsonObject &state, quint64 uid)
{
    const QJsonObject a = accountOf(state, uid);
    if (a.isEmpty())
        return notListed();
    if (a.value(QStringLiteral("admin")).toBool() && state.value(QStringLiteral("admins")).toInt() <= 1)
        return onlyAdmin();
    return QString();
}

AccountsHost systemAccountsHost()
{
    AccountsHost h;
    h.selfUid = ::getuid();
    h.nameTaken = systemNameTaken;
    h.passwordProblem = systemPasswordProblem;
    h.hash = systemHash;
    h.preparePicture = [](const QString &source, QString *copy) { return preparePicture(source, pictureDir(), copy); };
    h.pictureOk = systemPictureOk;
    h.passwd = [] { return ptyPasswd(); };
    h.pathExists = [](const QString &path) {
        struct stat st {};
        return ::lstat(QFile::encodeName(path).constData(), &st) == 0;
    };
    return h;
}

PictureRead readPicture(const QString &path, qint64 maxBytes, int maxSide)
{
    PictureRead r;
    if (!path.startsWith(QLatin1Char('/')) || path.size() > 4096 || path.contains(QChar(0))) {
        r.problem = PictureRead::Unreadable;
        return r;
    }
    // Never through a link, never a FIFO or a device (O_NONBLOCK: opening a FIFO does not wait for a writer).
    const int fd = ::open(QFile::encodeName(path).constData(), O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC | O_NOCTTY);
    if (fd < 0) {
        r.problem = errno == ELOOP ? PictureRead::Link : PictureRead::Unreadable;
        return r;
    }
    struct stat st {};
    if (::fstat(fd, &st) != 0 || !S_ISREG(st.st_mode)) {
        ::close(fd);
        r.problem = PictureRead::Unreadable;
        return r;
    }
    if (st.st_size > maxBytes) {
        ::close(fd);
        r.problem = PictureRead::TooLarge;
        return r;
    }
    QByteArray bytes;
    bytes.resize(static_cast<qsizetype>(st.st_size));
    qsizetype got = 0;
    while (got < bytes.size()) {
        const ssize_t n = ::read(fd, bytes.data() + got, static_cast<size_t>(bytes.size() - got));
        if (n < 0 && errno == EINTR)
            continue;
        if (n <= 0)
            break;
        got += n;
    }
    ::close(fd);
    bytes.truncate(got);
    // Only PNG and JPEG, told by their first bytes; nothing is ever given to a decoder Qt would choose by sniffing (an EPS
    // without a suffix goes to kimageformats' EPS reader, which runs Ghostscript; PDF, XCF and camera raw readers too).
    const bool png = bytes.startsWith(QByteArrayLiteral("\x89PNG\r\n\x1a\n"));
    const bool jpeg = bytes.startsWith(QByteArrayLiteral("\xff\xd8\xff"));
    if (!png && !jpeg) {
        r.problem = PictureRead::NotAPicture;
        return r;
    }
    r.format = png ? QByteArrayLiteral("png") : QByteArrayLiteral("jpeg");
    QBuffer buffer(&bytes);
    buffer.open(QIODevice::ReadOnly);
    QImageReader reader(&buffer, r.format);
    reader.setAutoDetectImageFormat(false);
    reader.setDecideFormatFromContent(false);
    reader.setAutoTransform(true); // a camera's orientation
    const QSize size = reader.size();
    if (!size.isValid() || size.width() > maxSide || size.height() > maxSide) {
        r.problem = PictureRead::TooLarge;
        return r;
    }
    r.image = reader.read();
    if (r.image.isNull())
        r.problem = PictureRead::Unreadable;
    return r;
}

QImage accountPicture(const QString &path, const QSize &size, QByteArray *decoder, const QString &iconDir)
{
    if (decoder)
        decoder->clear();
    if (!path.startsWith(iconDir) || path.size() <= iconDir.size() || !isShownLogin(path.mid(iconDir.size())))
        return {};
    PictureRead r = readPicture(path, kMaxPictureBytes, kMaxShownSide);
    if (decoder)
        *decoder = r.format;
    if (r.problem != PictureRead::Ok)
        return {};
    QImage image = r.image;
    const int side = qMin(image.width(), image.height());
    image = image.copy((image.width() - side) / 2, (image.height() - side) / 2, side, side);
    if (size.isValid() && !size.isEmpty() && (side > size.width() || side > size.height()))
        image = image.scaled(size, Qt::KeepAspectRatio, Qt::SmoothTransformation);
    return image;
}

QString preparePicture(const QString &source, const QString &dir, QString *copy)
{
    const PictureRead r = readPicture(source, kMaxSourceBytes, kMaxSourceSide);
    switch (r.problem) {
    case PictureRead::Ok:
        break;
    case PictureRead::Link:
        return QCoreApplication::translate("Accounts", "the picture is a link: choose the picture itself");
    case PictureRead::TooLarge:
        return QCoreApplication::translate("Accounts", "the picture is too large");
    case PictureRead::NotAPicture:
        return QCoreApplication::translate("Accounts", "the picture is not a PNG or JPEG image");
    case PictureRead::Unreadable:
        return QCoreApplication::translate("Accounts", "the picture cannot be read");
    }
    QImage image = r.image;
    const int side = qMin(image.width(), image.height());
    image = image.copy((image.width() - side) / 2, (image.height() - side) / 2, side, side);
    if (side > kPictureSide)
        image = image.scaled(kPictureSide, kPictureSide, Qt::IgnoreAspectRatio, Qt::SmoothTransformation);
    image = image.convertToFormat(QImage::Format_ARGB32);
    // A new file of mode 0600 (QTemporaryFile's), kept until AccountsService has read it.
    QTemporaryFile out(QDir(dir).filePath(QStringLiteral("gf-account-picture-XXXXXX.png")));
    out.setAutoRemove(false);
    if (!out.open())
        return QCoreApplication::translate("Accounts", "the picture cannot be prepared");
    if (!image.save(&out, "PNG") || !out.flush() || out.size() > kMaxPictureBytes) {
        out.remove();
        return QCoreApplication::translate("Accounts", "the picture cannot be prepared");
    }
    out.close();
    *copy = out.fileName();
    return QString();
}

// A locale as LANG names it ("fr_FR.UTF-8", "ca_ES.UTF-8@valencia"), or "" (the system's).
static bool isSessionLanguage(const QVariant &v)
{
    static const QRegularExpression re(QRegularExpression::anchoredPattern(QStringLiteral("([a-z]{2,3}(_[A-Z]{2})?\\.UTF-8(@[a-z]{2,16})?)?")));
    return isString(v) && re.match(v.toString()).hasMatch();
}

bool isAccountAction(const QVariantMap &op)
{
    return op.value(QStringLiteral("op")).toString().startsWith(QLatin1String("account."));
}

bool validAccountAction(const QVariantMap &op)
{
    const QString name = op.value(QStringLiteral("op")).toString();
    const QVariant uid = op.value(QStringLiteral("uid"));
    if (name == QLatin1String("account.create"))
        return (op.size() == 5 || (op.size() == 6 && isSessionLanguage(op.value(QStringLiteral("language")))))
            && isString(op.value(QStringLiteral("name"))) && isLoginName(op.value(QStringLiteral("name")).toString())
            && isFullName(op.value(QStringLiteral("fullName"))) && isAccountPassword(op.value(QStringLiteral("password")))
            && isBool(op.value(QStringLiteral("admin")));
    if (name == QLatin1String("account.delete"))
        return op.size() == 3 && toUid(uid, nullptr) && isBool(op.value(QStringLiteral("keepHome")));
    if (name == QLatin1String("account.setAdmin"))
        return op.size() == 3 && toUid(uid, nullptr) && isBool(op.value(QStringLiteral("admin")));
    if (name == QLatin1String("account.setName"))
        return op.size() == 3 && toUid(uid, nullptr) && isFullName(op.value(QStringLiteral("fullName")));
    if (name == QLatin1String("account.setPassword"))
        return op.size() == 3 && toUid(uid, nullptr) && isAccountPassword(op.value(QStringLiteral("password")));
    if (name == QLatin1String("account.setOwnPassword"))
        return op.size() == 3 && isAccountPassword(op.value(QStringLiteral("current"))) && isAccountPassword(op.value(QStringLiteral("password")));
    if (name == QLatin1String("account.setPicture")) {
        const QVariant file = op.value(QStringLiteral("file"));
        return op.size() == 3 && toUid(uid, nullptr) && isString(file) && file.toString().startsWith(QLatin1Char('/')) && file.toString().size() <= 4096
            && !file.toString().contains(QChar(0));
    }
    return false;
}

QString runOwnPassword(BusCaller &sessionBus, const QVariantMap &op, const AccountsHost &host, QString *vault)
{
    if (vault)
        vault->clear();
    if (!validAccountAction(op) || op.value(QStringLiteral("op")).toString() != QLatin1String("account.setOwnPassword"))
        return QCoreApplication::translate("SystemBus", "invalid request");
    const QString current = op.value(QStringLiteral("current")).toString();
    const QString next = op.value(QStringLiteral("password")).toString();
    if (current == next)
        return QCoreApplication::translate("Accounts", "the new password is the same as the current one");
    QString detail;
    const QString weak = host.passwordProblem ? host.passwordProblem(next, qEnvironmentVariable("USER"), &detail) : QString();
    if (!weak.isEmpty())
        return detail.isEmpty() ? weak : weak + QStringLiteral(": ") + rawReason(detail);
    std::unique_ptr<PasswdPeer> peer = host.passwd ? host.passwd() : nullptr;
    if (!peer)
        return QCoreApplication::translate("Accounts", "the password service cannot be started");
    const OwnPasswordResult r = changeOwnPassword(*peer, current, next);
    // A failure, or an unknown outcome (the Vault is then left alone: re-keying it to a password passwd may not have set
    // would lock the person out of it).
    if (!r.reason.isEmpty())
        return r.detail.isEmpty() ? r.reason : r.reason + QStringLiteral(": ") + rawReason(r.detail);
    const VaultOutcome v = rekeyLoginKeyring(sessionBus, current, next);
    if (vault)
        *vault = vaultCode(v);
    return QString();
}

QString runAccountAction(BusCaller &bus, const QVariantMap &op, const AccountsHost &host)
{
    if (!validAccountAction(op))
        return QCoreApplication::translate("SystemBus", "invalid request");
    const QString name = op.value(QStringLiteral("op")).toString();
    if (name == QLatin1String("account.setOwnPassword"))
        return runOwnPassword(bus, op, host, nullptr);

    if (name == QLatin1String("account.create")) {
        const QString login = op.value(QStringLiteral("name")).toString();
        const QString fullName = op.value(QStringLiteral("fullName")).toString().trimmed();
        const QString password = op.value(QStringLiteral("password")).toString();
        // A name the system already has (a user, or a group useradd would clash with), or one AccountsService knows.
        if (host.nameTaken && host.nameTaken(login))
            return QCoreApplication::translate("Accounts", "that name is already used on this computer");
        const BusReply known = bus.call(kAccounts, kAccountsPath, kAccounts, QStringLiteral("FindUserByName"), {login}, kReadMs);
        if (known.ok)
            return QCoreApplication::translate("Accounts", "that name is already used on this computer");
        if (!known.error.contains(QLatin1String("UserDoesNotExist")) && !known.error.contains(QLatin1String("Error.Failed")))
            return fail(known.error);
        QString detail;
        const QString weak = host.passwordProblem ? host.passwordProblem(password, login, &detail) : QString();
        if (!weak.isEmpty())
            return detail.isEmpty() ? weak : weak + QStringLiteral(": ") + rawReason(detail);
        const QString hash = host.hash ? host.hash(password) : QString();
        if (hash.isEmpty())
            return QCoreApplication::translate("Accounts", "the password could not be prepared");
        // A home folder kept from an earlier removal (useradd reuses it): never erased by the rollback below. The path is
        // useradd's default (HOME=/home on Arch and Omarchy); a new account whose home turns out elsewhere keeps its files too.
        const QString expectedHome = QStringLiteral("/home/") + login;
        const bool homeExisted = host.pathExists ? host.pathExists(expectedHome) : true;
        BusReply created;
        const QString refused = privileged(bus, kAccountsPath, kAccounts, QStringLiteral("CreateUser"),
                                           {login, fullName, op.value(QStringLiteral("admin")).toBool() ? kAdministrator : kStandard}, &created);
        if (!refused.isEmpty())
            return refused; // nothing was made
        const QString path = created.args.isEmpty() ? QString() : cast<QDBusObjectPath>(created.args.first()).path();
        const QString unset = path.isEmpty() ? QCoreApplication::translate("SystemBus", "empty reply")
                                             : privileged(bus, path, kAccountsUser, QStringLiteral("SetPassword"), {hash, QString()});
        if (unset.isEmpty()) {
            // The language the new account starts in (audit 2, A1-07): AccountsService keeps it, and the account's first Grassfield
            // session takes it (packaging/bin/grassfield-language-seed). An account without it works, in the system's language: a
            // refusal here is for the journal, never a reason to say that the account was not made.
            const QString language = op.value(QStringLiteral("language")).toString();
            const QString kept = language.isEmpty() ? QString() : privileged(bus, path, kAccountsUser, QStringLiteral("SetLanguage"), {language}); // i18n-ignore: a name, not a text
            if (!kept.isEmpty())
                qWarning().noquote() << "settings: the new account's language was not kept:" << kept;
            return QString();
        }
        // No password: the new account goes again with its home folder, so nothing is left half made.
        const BusReply uidReply = path.isEmpty() ? BusReply{}
                                                 : bus.call(kAccounts, path, kProps, QStringLiteral("Get"), {kAccountsUser, QStringLiteral("Uid")}, kReadMs);
        const quint64 uid = uidReply.ok && !uidReply.args.isEmpty() ? unwrap(uidReply.args.first()).toULongLong() : 0;
        const BusReply homeReply = path.isEmpty() ? BusReply{}
                                                  : bus.call(kAccounts, path, kProps, QStringLiteral("Get"), {kAccountsUser, QStringLiteral("HomeDirectory")}, kReadMs);
        const QString home = homeReply.ok && !homeReply.args.isEmpty() ? unwrap(homeReply.args.first()).toString() : QString();
        const bool removeFiles = !homeExisted && home == expectedHome;
        if (uid != 0 && privileged(bus, kAccountsPath, kAccounts, QStringLiteral("DeleteUser"), {static_cast<qint64>(uid), removeFiles}).isEmpty())
            return QCoreApplication::translate("Accounts", "its password could not be set, so the new account was removed again: %1").arg(unset);
        return QCoreApplication::translate("Accounts", "the new account “%1” has no password and could not be removed again: nobody can log in to it until you remove it: %2").arg(login, unset);
    }

    quint64 uid = 0;
    toUid(op.value(QStringLiteral("uid")), &uid);
    // The account as AccountsService lists it now: never one the page names from an older state, never a system account.
    const Accounts now = readAccounts(bus, host.selfUid, host.pictureOk);
    if (!now.state.ok)
        return now.state.error;
    const QString path = now.paths.value(uid);
    if (path.isEmpty())
        return notListed();

    if (name == QLatin1String("account.delete")) {
        const QString problem = removalProblem(now.state.json, uid);
        if (!problem.isEmpty())
            return problem;
        return privileged(bus, kAccountsPath, kAccounts, QStringLiteral("DeleteUser"),
                          {static_cast<qint64>(uid), !op.value(QStringLiteral("keepHome")).toBool()});
    }
    if (name == QLatin1String("account.setAdmin")) {
        const bool admin = op.value(QStringLiteral("admin")).toBool();
        if (!admin) {
            const QString problem = demotionProblem(now.state.json, uid);
            if (!problem.isEmpty())
                return problem;
        }
        return privileged(bus, path, kAccountsUser, QStringLiteral("SetAccountType"), {admin ? kAdministrator : kStandard});
    }
    if (name == QLatin1String("account.setName"))
        return privileged(bus, path, kAccountsUser, QStringLiteral("SetRealName"), {op.value(QStringLiteral("fullName")).toString().trimmed()});
    if (name == QLatin1String("account.setPassword")) {
        // One's own password goes through PAM with the current password (account.setOwnPassword), never through an
        // administrator.
        if (uid == host.selfUid)
            return QCoreApplication::translate("Accounts", "your own password is changed with your current password");
        const QString password = op.value(QStringLiteral("password")).toString();
        const QString login = accountOf(now.state.json, uid).value(QStringLiteral("name")).toString();
        QString detail;
        const QString weak = host.passwordProblem ? host.passwordProblem(password, login, &detail) : QString();
        if (!weak.isEmpty())
            return detail.isEmpty() ? weak : weak + QStringLiteral(": ") + rawReason(detail);
        const QString hash = host.hash ? host.hash(password) : QString();
        if (hash.isEmpty())
            return QCoreApplication::translate("Accounts", "the password could not be prepared");
        return privileged(bus, path, kAccountsUser, QStringLiteral("SetPassword"), {hash, QString()});
    }
    if (name == QLatin1String("account.setPicture")) {
        QString copy;
        const QString problem = host.preparePicture ? host.preparePicture(op.value(QStringLiteral("file")).toString(), &copy)
                                                    : QCoreApplication::translate("Accounts", "the picture cannot be prepared");
        if (!problem.isEmpty())
            return problem;
        const QString result = privileged(bus, path, kAccountsUser, QStringLiteral("SetIconFile"), {copy});
        QFile::remove(copy);
        return result;
    }
    return QCoreApplication::translate("SystemBus", "invalid request");
}

} // namespace grassfield::settings
