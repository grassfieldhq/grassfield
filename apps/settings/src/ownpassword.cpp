#include "ownpassword.h"

#include <QCoreApplication>
#include <QDBusArgument>
#include <QDBusMetaType>
#include <QDBusObjectPath>
#include <QDBusVariant>
#include <QElapsedTimer>
#include <QCryptographicHash>
#include <QDebug>
#include <QFile>
#include <QMessageAuthenticationCode>
#include <QRegularExpression>

#include <cerrno>
#include <csignal>
#include <cstring>
#include <vector>

#include <fcntl.h>
#include <openssl/bn.h>
#include <openssl/evp.h>
#include <openssl/rand.h>
#include <poll.h>
#include <pty.h>
#include <sys/wait.h>
#include <termios.h>
#include <unistd.h>

// Settings > Users, one's own password through PAM (ADR-0077 section 1b). Security-sensitive (R12).

QDBusArgument &operator<<(QDBusArgument &arg, const grassfield::settings::SecretValue &s)
{
    arg.beginStructure();
    arg << s.session << s.parameters << s.value << s.contentType;
    arg.endStructure();
    return arg;
}

const QDBusArgument &operator>>(const QDBusArgument &arg, grassfield::settings::SecretValue &s)
{
    arg.beginStructure();
    arg >> s.session >> s.parameters >> s.value >> s.contentType;
    arg.endStructure();
    return arg;
}

namespace grassfield::settings {

namespace {

constexpr const char *kUnknownOutcome = QT_TRANSLATE_NOOP("Accounts", "it is not known whether the password changed: the system stopped answering after the new one");
constexpr int kReadMs = 3000;
constexpr int kKeyringMs = 30000;
constexpr int kMaxTranscript = 16384;
constexpr int kMaxDetail = 400;

void wipe(QByteArray &b)
{
    if (!b.isEmpty())
        explicit_bzero(b.data(), static_cast<size_t>(b.size()));
    b.clear();
}

class PtyPasswd : public PasswdPeer
{
public:
    explicit PtyPasswd(QString program)
        : m_program(std::move(program))
    {
    }
    ~PtyPasswd() override
    {
        if (m_pid > 0)
            finish(true);
    }

    bool start(QString *error) override
    {
        const QByteArray program = QFile::encodeName(m_program);
        // Everything the child needs is made before fork: after it, only async-signal-safe calls.
        const char *argv[] = {program.constData(), nullptr};
        const char *envp[] = {"LC_ALL=C", "LANG=C", "PATH=/usr/bin:/bin", "TERM=dumb", nullptr};
        int master = -1;
        const pid_t pid = forkpty(&master, nullptr, nullptr, nullptr);
        if (pid < 0) {
            if (error)
                *error = QString::fromLocal8Bit(std::strerror(errno));
            return false;
        }
        if (pid == 0) {
            // The terminal echoes nothing (passwd turns it off around each prompt too).
            struct termios t {};
            if (tcgetattr(STDIN_FILENO, &t) == 0) {
                t.c_lflag &= ~static_cast<tcflag_t>(ECHO | ECHONL);
                tcsetattr(STDIN_FILENO, TCSANOW, &t);
            }
            ::close_range(3, ~0U, 0);
            execve(argv[0], const_cast<char *const *>(argv), const_cast<char *const *>(envp));
            _exit(127);
        }
        m_pid = pid;
        m_fd = master;
        ::fcntl(m_fd, F_SETFD, FD_CLOEXEC);
        return true;
    }

    QByteArray read(int timeoutMs, bool *eof) override
    {
        *eof = false;
        if (m_fd < 0) {
            *eof = true;
            return {};
        }
        struct pollfd p {m_fd, POLLIN, 0};
        const int r = ::poll(&p, 1, timeoutMs);
        if (r <= 0)
            return {};
        char buf[1024];
        const ssize_t n = ::read(m_fd, buf, sizeof buf);
        if (n <= 0) {
            // EIO: the child closed the terminal (it ended).
            *eof = true;
            explicit_bzero(buf, sizeof buf);
            return {};
        }
        QByteArray out(buf, n);
        explicit_bzero(buf, sizeof buf);
        return out;
    }

    bool write(const QByteArray &bytes) override
    {
        qsizetype done = 0;
        while (done < bytes.size()) {
            const ssize_t n = ::write(m_fd, bytes.constData() + done, static_cast<size_t>(bytes.size() - done));
            if (n < 0 && errno == EINTR)
                continue;
            if (n <= 0)
                return false;
            done += n;
        }
        return true;
    }

    int finish(bool kill) override
    {
        if (m_pid <= 0)
            return -1;
        int status = 0;
        pid_t got = 0;
        if (!kill) {
            // It said its last word: a moment to exit by itself.
            for (int i = 0; i < 40 && (got = ::waitpid(m_pid, &status, WNOHANG)) == 0; ++i)
                ::usleep(50000);
        }
        if (got == 0 || kill) {
            ::kill(m_pid, SIGKILL);
            ::waitpid(m_pid, &status, 0);
            status = -1;
        } else if (got < 0) {
            status = -1;
        }
        m_pid = -1;
        if (m_fd >= 0)
            ::close(m_fd);
        m_fd = -1;
        if (status < 0 || !WIFEXITED(status))
            return -1;
        return WEXITSTATUS(status);
    }

private:
    QString m_program;
    pid_t m_pid = -1;
    int m_fd = -1;
};

enum class Prompt { None, Current, New, Retype, Other };

// The last line passwd wrote, if it is a prompt (C locale: libpam's "Current password: ", "New password: ", "Retype new
// password: ", with an optional service word as in "Current UNIX password: ").
Prompt promptOf(const QByteArray &transcript)
{
    QByteArray tail = transcript;
    const qsizetype nl = qMax(tail.lastIndexOf('\n'), tail.lastIndexOf('\r'));
    if (nl >= 0)
        tail = tail.mid(nl + 1);
    tail = tail.trimmed().toLower();
    if (!tail.endsWith(':'))
        return Prompt::None;
    static const QRegularExpression current(QStringLiteral("^\\(?current\\)?( [a-z]+)? password:$"));
    static const QRegularExpression fresh(QStringLiteral("^new( [a-z]+)? password:$"));
    static const QRegularExpression retype(QStringLiteral("^retype new( [a-z]+)? password:$")); // i18n-ignore: passwd's C-locale prompt, matched
    const QString t = QString::fromLatin1(tail);
    if (current.match(t).hasMatch())
        return Prompt::Current;
    if (fresh.match(t).hasMatch())
        return Prompt::New;
    if (retype.match(t).hasMatch())
        return Prompt::Retype;
    return t.contains(QLatin1String("password")) ? Prompt::Other : Prompt::None;
}

// passwd's and PAM's words for Show Details: printable lines, no prompt, never a password, at most kMaxDetail characters.
QString detailOf(const QByteArray &transcript, const QByteArray &current, const QByteArray &next)
{
    QByteArray t = transcript;
    if (!current.isEmpty())
        t.replace(current, QByteArrayLiteral("…"));
    if (!next.isEmpty())
        t.replace(next, QByteArrayLiteral("…"));
    QStringList lines;
    for (const QByteArray &raw : t.split('\n')) {
        QString line = QString::fromUtf8(raw).trimmed();
        line.remove(QRegularExpression(QStringLiteral("[\\x00-\\x1f\\x7f]")));
        if (line.isEmpty() || promptOf(raw) != Prompt::None || line.startsWith(QLatin1String("Changing password for"))) // i18n-ignore: passwd's C-locale line, matched
            continue;
        lines << line;
    }
    wipe(t);
    return lines.join(QLatin1Char(' ')).left(kMaxDetail);
}

} // namespace

std::unique_ptr<PasswdPeer> ptyPasswd(const QString &program)
{
    return std::make_unique<PtyPasswd>(program);
}

OwnPasswordResult changeOwnPassword(PasswdPeer &peer, const QString &current, const QString &next, int stepMs, int totalMs)
{
    OwnPasswordResult result;
    QString startError;
    if (!peer.start(&startError)) {
        result.reason = QCoreApplication::translate("Accounts", "the password service cannot be started");
        result.detail = startError.left(kMaxDetail);
        return result;
    }
    QByteArray cur = current.toUtf8();
    QByteArray nxt = next.toUtf8();
    QByteArray transcript;
    // Where the words since the last answer begin (what PAM said about it).
    qsizetype sinceAnswer = 0;
    bool sentCurrent = false, sentNew = false, sentRetype = false;
    QElapsedTimer total;
    total.start();
    QElapsedTimer step;
    step.start();

    const auto answer = [&](const QByteArray &secret) {
        QByteArray line = secret + '\n';
        const bool ok = peer.write(line);
        wipe(line);
        sinceAnswer = transcript.size();
        step.restart();
        return ok;
    };
    const auto stop = [&](const char *reason, bool withDetail) {
        peer.finish(true);
        result.reason = QCoreApplication::translate("Accounts", reason);
        if (withDetail)
            result.detail = detailOf(transcript.mid(sinceAnswer), cur, nxt);
    };
    // The new password was typed twice: shadow may already hold it, whatever passwd says next. A passwd that stops answering
    // or goes away now leaves the outcome unknown (review of the Users pane, LOW-2): said so, and the Vault is left alone.
    const auto unknown = [&]() {
        peer.finish(true);
        result.unknown = true;
        result.reason = QCoreApplication::translate("Accounts", kUnknownOutcome);
        result.detail = detailOf(transcript.mid(sinceAnswer), cur, nxt);
    };

    while (true) {
        if (total.elapsed() > totalMs || step.elapsed() > stepMs) {
            if (sentRetype)
                unknown();
            else
                stop(QT_TRANSLATE_NOOP("Accounts", "the password service did not answer in time"), true);
            break;
        }
        bool eof = false;
        QByteArray chunk = peer.read(qMax(1, qMin(250, stepMs - static_cast<int>(step.elapsed()))), &eof);
        const bool got = !chunk.isEmpty();
        if (got) {
            transcript += chunk;
            wipe(chunk);
            if (transcript.size() > kMaxTranscript) {
                if (sentRetype)
                    unknown();
                else
                    stop(QT_TRANSLATE_NOOP("Accounts", "the password service answered in an unexpected way"), false);
                break;
            }
        }
        if (eof) {
            const int status = peer.finish(false);
            const QByteArray said = transcript.toLower();
            if (status == 0 && said.contains("password updated successfully")) { // i18n-ignore: passwd's C-locale words, matched
                // Done.
            } else if (sentRetype && status <= 0) {
                // After the new password went in twice: ended by a signal, its status lost, or a zero status without passwd's
                // words of success (counter-review, LOW-1). Nobody can tell whether shadow holds the new password.
                result.unknown = true;
                result.reason = QCoreApplication::translate("Accounts", kUnknownOutcome);
                result.detail = detailOf(transcript.mid(sinceAnswer), cur, nxt);
            } else if (sentCurrent && !sentNew) {
                result.reason = QCoreApplication::translate("Accounts", "the current password is not correct");
                result.detail = detailOf(transcript.mid(sinceAnswer), cur, nxt);
            } else if (said.contains("you must wait longer")) { // i18n-ignore: PAM's C-locale words, matched
                result.reason = QCoreApplication::translate("Accounts", "it was changed too recently: try again later");
                result.detail = detailOf(transcript, cur, nxt);
            } else {
                result.reason = QCoreApplication::translate("Accounts", "the password could not be changed");
                result.detail = detailOf(transcript, cur, nxt);
            }
            break;
        }
        // Only what came after the last answer can be a new prompt (the old one is still at the end until passwd writes).
        if (!got || transcript.size() == sinceAnswer)
            continue;
        switch (promptOf(transcript.mid(sinceAnswer))) {
        case Prompt::None:
            continue;
        case Prompt::Current:
            if (sentCurrent) {
                stop(QT_TRANSLATE_NOOP("Accounts", "the current password is not correct"), true);
                break;
            }
            sentCurrent = true;
            if (!answer(cur))
                stop(QT_TRANSLATE_NOOP("Accounts", "the password service stopped"), false);
            continue;
        case Prompt::New:
            if (sentNew) {
                // PAM refused the new password and asks again: never a second try.
                stop(QT_TRANSLATE_NOOP("Accounts", "the new password was not accepted"), true);
                break;
            }
            sentNew = true;
            if (!answer(nxt))
                stop(QT_TRANSLATE_NOOP("Accounts", "the password service stopped"), false);
            continue;
        case Prompt::Retype:
            if (!sentNew || sentRetype) {
                stop(QT_TRANSLATE_NOOP("Accounts", "the password service asked something unexpected"), true);
                break;
            }
            sentRetype = true;
            if (!answer(nxt))
                stop(QT_TRANSLATE_NOOP("Accounts", "the password service stopped"), false);
            continue;
        case Prompt::Other:
            stop(QT_TRANSLATE_NOOP("Accounts", "the password service asked something unexpected"), true);
            break;
        }
        break;
    }
    wipe(cur);
    wipe(nxt);
    wipe(transcript);
    return result;
}

namespace {

// The Secret Service's encrypted transfer, "dh-ietf1024-sha256-aes128-cbc-pkcs7" (as gnome-keyring's gkd-secret-session.c and
// libsecret do it): Diffie-Hellman in RFC 2409's 1024-bit MODP group with generator 2; the shared secret, big-endian and
// padded to the prime's 128 bytes, through HKDF-SHA256 (no salt: a zero salt of the hash's length; no info) to a 16-byte
// AES-128 key; each secret AES-128-CBC with PKCS#7 padding under a random 16-byte IV, the IV as the secret's parameters.
struct DhKeys {
    BIGNUM *priv = nullptr;
    QByteArray pub;
    ~DhKeys() { BN_clear_free(priv); }
};

bool dhKeys(DhKeys *keys)
{
    BN_CTX *ctx = BN_CTX_new();
    BIGNUM *p = BN_get_rfc2409_prime_1024(nullptr);
    BIGNUM *g = BN_new();
    BIGNUM *range = BN_new();
    BIGNUM *y = BN_new();
    keys->priv = BN_secure_new();
    // The private value is generated from OpenSSL's private DRBG (its result checked: a failure ends the encrypted session, it
    // never falls back to plain) and marked BN_FLG_CONSTTIME, so every modular exponentiation with it (here and in dhAesKey)
    // takes OpenSSL's constant-time path.
    bool ok = ctx && p && g && range && y && keys->priv && BN_set_word(g, 2) && BN_copy(range, p) && BN_sub_word(range, 3)
        && BN_priv_rand_range(keys->priv, range) == 1 && BN_add_word(keys->priv, 2); // in [2, p - 2]
    if (ok) {
        BN_set_flags(keys->priv, BN_FLG_CONSTTIME);
        ok = BN_mod_exp(y, g, keys->priv, p, ctx) == 1;
    }
    if (ok) {
        keys->pub.resize(BN_num_bytes(y));
        BN_bn2bin(y, reinterpret_cast<unsigned char *>(keys->pub.data()));
    }
    BN_free(y);
    BN_free(range);
    BN_free(g);
    BN_free(p);
    BN_CTX_free(ctx);
    return ok;
}

// The AES key from the peer's public value; "" when the value is not one (1 < Y < p - 1).
QByteArray dhAesKey(const DhKeys &keys, const QByteArray &peer)
{
    BN_CTX *ctx = BN_CTX_new();
    BIGNUM *p = BN_get_rfc2409_prime_1024(nullptr);
    BIGNUM *y = BN_bin2bn(reinterpret_cast<const unsigned char *>(peer.constData()), static_cast<int>(peer.size()), nullptr);
    BIGNUM *pm1 = BN_new();
    BIGNUM *k = BN_secure_new();
    QByteArray key;
    QByteArray shared(128, '\0');
    const bool ok = ctx && p && y && pm1 && k && BN_copy(pm1, p) && BN_sub_word(pm1, 1) && !BN_is_zero(y) && !BN_is_one(y)
        && BN_cmp(y, pm1) < 0 && BN_mod_exp(k, y, keys.priv, p, ctx)
        && BN_bn2binpad(k, reinterpret_cast<unsigned char *>(shared.data()), static_cast<int>(shared.size())) == shared.size();
    if (ok) {
        // HKDF-SHA256 (RFC 5869): PRK = HMAC(zero salt, IKM); OKM = HMAC(PRK, info | 0x01), the first 16 bytes.
        QByteArray prk = QMessageAuthenticationCode::hash(shared, QByteArray(32, '\0'), QCryptographicHash::Sha256);
        QByteArray okm = QMessageAuthenticationCode::hash(QByteArray(1, '\x01'), prk, QCryptographicHash::Sha256);
        key = okm.left(16);
        wipe(prk);
        wipe(okm);
    }
    wipe(shared);
    BN_clear_free(k);
    BN_free(pm1);
    BN_free(y);
    BN_free(p);
    BN_CTX_free(ctx);
    return key;
}

// AES-128-CBC with PKCS#7 padding; "" when it failed.
QByteArray aesEncrypt(const QByteArray &key, const QByteArray &iv, const QByteArray &plain)
{
    QByteArray out(plain.size() + 16, '\0');
    int n = 0, tail = 0;
    EVP_CIPHER_CTX *ctx = EVP_CIPHER_CTX_new();
    const bool ok = ctx && key.size() == 16 && iv.size() == 16
        && EVP_EncryptInit_ex(ctx, EVP_aes_128_cbc(), nullptr, reinterpret_cast<const unsigned char *>(key.constData()),
                              reinterpret_cast<const unsigned char *>(iv.constData()))
        && EVP_EncryptUpdate(ctx, reinterpret_cast<unsigned char *>(out.data()), &n, reinterpret_cast<const unsigned char *>(plain.constData()),
                             static_cast<int>(plain.size()))
        && EVP_EncryptFinal_ex(ctx, reinterpret_cast<unsigned char *>(out.data()) + n, &tail);
    EVP_CIPHER_CTX_free(ctx);
    if (!ok) {
        wipe(out);
        return {};
    }
    out.truncate(n + tail);
    return out;
}

QDBusObjectPath objectPathOf(const QVariant &v)
{
    return v.metaType() == QMetaType::fromType<QDBusArgument>() ? qdbus_cast<QDBusObjectPath>(qvariant_cast<QDBusArgument>(v))
                                                                : qvariant_cast<QDBusObjectPath>(v);
}

QByteArray bytesOf(const QVariant &v)
{
    QVariant u = v;
    if (u.metaType() == QMetaType::fromType<QDBusVariant>())
        u = qvariant_cast<QDBusVariant>(u).variant();
    if (u.metaType() == QMetaType::fromType<QDBusArgument>())
        return qdbus_cast<QByteArray>(qvariant_cast<QDBusArgument>(u));
    return u.toByteArray();
}

// "There is no such thing here": no Secret Service, no login collection.
bool absent(const QString &error)
{
    for (const char *name : {"ServiceUnknown", "NameHasNoOwner", "UnknownObject", "UnknownMethod", "UnknownInterface", "NoSuchObject"}) // i18n-ignore: D-Bus error names, matched
        if (error.contains(QLatin1String(name)))
            return true;
    return false;
}

} // namespace

VaultOutcome rekeyLoginKeyring(BusCaller &bus, const QString &current, const QString &next)
{
    return rekeyLoginKeyring(bus, current, next, [](unsigned char *buf, int n) { return RAND_bytes(buf, n); });
}

VaultOutcome rekeyLoginKeyring(BusCaller &bus, const QString &current, const QString &next, const std::function<int(unsigned char *, int)> &randomBytes)
{
    static const bool registered = [] {
        qDBusRegisterMetaType<SecretValue>();
        return true;
    }();
    Q_UNUSED(registered)
    VaultOutcome out;
    const QString service = QStringLiteral("org.freedesktop.secrets");
    const QString root = QStringLiteral("/org/freedesktop/secrets");
    const QString login = QStringLiteral("/org/freedesktop/secrets/collection/login");
    // Is there a login keyring at all? No Secret Service or no login collection: no Vault. Anything else (a timeout, a
    // refusal) is not "no Vault": the re-key failed and the page says so (review of the Users pane, LOW-3).
    const BusReply label = bus.call(service, login, QStringLiteral("org.freedesktop.DBus.Properties"), QStringLiteral("Get"),
                                    {QStringLiteral("org.freedesktop.Secret.Collection"), QStringLiteral("Label")}, kReadMs);
    if (!label.ok) {
        out.result = absent(label.error) ? VaultOutcome::None : VaultOutcome::Failed;
        return out;
    }
    // The encrypted session first (review of the Users pane, LOW-4). "plain" ONLY when gnome-keyring explicitly refuses the
    // algorithm: org.freedesktop.DBus.Error.NotSupported, what gkd-secret-session.c answers for one it does not know. A failed key
    // generation, a timeout, any other error or a bad answer is "failed", never plain (counter-review, INFO-3).
    const auto failed = [&](const char *why) {
        qInfo().noquote() << "users: the Vault was not re-keyed:" << why; // i18n-ignore: a log line, no secret in it
        out.result = VaultOutcome::Failed;
        return out;
    };
    DhKeys keys;
    if (!dhKeys(&keys))
        return failed("the Diffie-Hellman keys could not be made"); // i18n-ignore: a log line
    QByteArray aesKey;
    QDBusObjectPath session;
    const BusReply dh = bus.call(service, root, QStringLiteral("org.freedesktop.Secret.Service"), QStringLiteral("OpenSession"),
                                 {QStringLiteral("dh-ietf1024-sha256-aes128-cbc-pkcs7"), QVariant::fromValue(QDBusVariant(keys.pub))}, kReadMs);
    const bool refusedAlgorithm = !dh.ok && dh.error.startsWith(QLatin1String("org.freedesktop.DBus.Error.NotSupported")); // i18n-ignore: an error name
    if (dh.ok) {
        if (dh.args.size() < 2)
            return failed("the encrypted session's answer was malformed"); // i18n-ignore: a log line
        session = objectPathOf(dh.args.at(1));
        aesKey = dhAesKey(keys, bytesOf(dh.args.at(0)));
        if (aesKey.isEmpty()) {
            if (!session.path().isEmpty())
                bus.call(service, session.path(), QStringLiteral("org.freedesktop.Secret.Session"), QStringLiteral("Close"), {}, kReadMs);
            return failed("the encrypted session's key could not be derived"); // i18n-ignore: a log line
        }
    } else if (!refusedAlgorithm) {
        return failed("the encrypted session could not be opened"); // i18n-ignore: a log line
    }
    if (aesKey.isEmpty()) {
        const BusReply plain = bus.call(service, root, QStringLiteral("org.freedesktop.Secret.Service"), QStringLiteral("OpenSession"),
                                        {QStringLiteral("plain"), QVariant::fromValue(QDBusVariant(QString()))}, kReadMs);
        if (!plain.ok || plain.args.size() < 2) {
            out.result = VaultOutcome::Failed;
            return out;
        }
        session = objectPathOf(plain.args.at(1));
        out.session = QStringLiteral("plain"); // i18n-ignore: a session kind
    } else {
        out.session = QStringLiteral("dh-ietf1024-sha256-aes128-cbc-pkcs7"); // i18n-ignore: a session kind
    }
    qInfo().noquote() << "users: the Vault's re-key runs in the" << out.session << "Secret Service session"; // i18n-ignore: a log line, no secret in it
    // Each secret's IV from OpenSSL's DRBG, its result checked: a failed draw is never a zero or partial IV, the whole re-key
    // fails instead (counter-review, LOW-2). A secret whose encryption failed is empty, and nothing is sent.
    const auto secret = [&](const QString &text) {
        SecretValue v{session, QByteArray(), text.toUtf8(), QStringLiteral("text/plain")};
        if (!aesKey.isEmpty()) {
            QByteArray iv(16, '\0');
            const bool drawn = randomBytes(reinterpret_cast<unsigned char *>(iv.data()), 16) == 1;
            QByteArray encrypted = drawn ? aesEncrypt(aesKey, iv, v.value) : QByteArray();
            wipe(v.value);
            v.parameters = drawn ? iv : QByteArray();
            v.value = encrypted;
        }
        return v;
    };
    SecretValue original = secret(current);
    SecretValue master = secret(next);
    const BusReply changed = (!aesKey.isEmpty() && (original.value.isEmpty() || master.value.isEmpty()))
        ? BusReply{false, {}, QStringLiteral("encryption failed")} // i18n-ignore: an internal error, mapped below
        : bus.call(service, root, QStringLiteral("org.gnome.keyring.InternalUnsupportedGuiltRiddenInterface"), QStringLiteral("ChangeWithMasterPassword"),
                   {QVariant::fromValue(QDBusObjectPath(login)), QVariant::fromValue(original), QVariant::fromValue(master)}, kKeyringMs);
    wipe(original.value);
    wipe(master.value);
    wipe(aesKey);
    bus.call(service, session.path(), QStringLiteral("org.freedesktop.Secret.Session"), QStringLiteral("Close"), {}, kReadMs);
    qInfo().noquote() << "users: the Vault's re-key answered" << (changed.ok ? QStringLiteral("ok") : changed.error.section(QLatin1Char(':'), 0, 0)); // i18n-ignore: a log line, the error's name only
    if (changed.ok)
        out.result = VaultOutcome::Updated;
    else if (changed.error.startsWith(QLatin1String("org.gnome.keyring.Error.Denied"))) // i18n-ignore: gnome-keyring's error name
        out.result = VaultOutcome::OwnPassword; // the original did not open it: the keyring has a password of its own
    else
        out.result = VaultOutcome::Failed;
    return out;
}

QString vaultCode(const VaultOutcome &v)
{
    switch (v.result) {
    case VaultOutcome::Updated:
        return QStringLiteral("updated"); // i18n-ignore: a code the page words
    case VaultOutcome::None:
        return QStringLiteral("none"); // i18n-ignore: a code the page words
    case VaultOutcome::OwnPassword:
        return QStringLiteral("own"); // i18n-ignore: a code the page words
    case VaultOutcome::Failed:
        break;
    }
    return QStringLiteral("failed"); // i18n-ignore: a code the page words
}

} // namespace grassfield::settings
