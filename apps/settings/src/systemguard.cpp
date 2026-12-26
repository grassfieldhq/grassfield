#include "systemguard.h"

#include "colorprofiles.h"
#include "runmode.h"

#include <algorithm>
#include <cstdlib>

#include <QDir>
#include <QFileInfo>
#include <QList>
#include <QRegularExpression>
#include <QUrl>

namespace grassfield::settings {

bool devSession()
{
    return grassfield::apps::runmode::dev();
}

bool isUuid(const QString &s)
{
    static const QRegularExpression re(QRegularExpression::anchoredPattern(QStringLiteral("[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}")));
    return re.match(s).hasMatch();
}

QString vpnFileKind(const QByteArray &text)
{
    const QString t = QString::fromUtf8(text);
    static const QRegularExpression interface(QStringLiteral("^\\s*\\[interface\\]\\s*$"), QRegularExpression::MultilineOption | QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression key(QStringLiteral("^\\s*privatekey\\s*="), QRegularExpression::MultilineOption | QRegularExpression::CaseInsensitiveOption);
    static const QRegularExpression openvpn(QStringLiteral("^\\s*(client\\s*$|remote\\s+\\S+|tls-client\\s*$)"), QRegularExpression::MultilineOption);
    if (interface.match(t).hasMatch())
        return key.match(t).hasMatch() ? QStringLiteral("wireguard") : QString(); // i18n-ignore: nmcli's name of the kind
    return openvpn.match(t).hasMatch() ? QStringLiteral("openvpn") : QString(); // i18n-ignore: nmcli's name of the kind
}

QString vpnInterfaceName(const QString &fileName)
{
    QString name;
    for (const QChar c : fileName.normalized(QString::NormalizationForm_D)) {
        const ushort u = c.unicode();
        if ((u >= 'a' && u <= 'z') || (u >= 'A' && u <= 'Z') || (u >= '0' && u <= '9') || u == '_')
            name += c;
        else if (!name.isEmpty() && !name.endsWith(QLatin1Char('-')) && c.category() != QChar::Mark_NonSpacing)
            name += QLatin1Char('-');
    }
    name = name.left(15);
    while (name.endsWith(QLatin1Char('-')))
        name.chop(1);
    // Two names Linux keeps for itself.
    return name.isEmpty() || name == QLatin1String("all") || name == QLatin1String("default") ? QStringLiteral("vpn") : name; // i18n-ignore: a name, not a text
}

QString importedUuid(const QString &nmcliOutput)
{
    static const QRegularExpression re(QStringLiteral("\\(([0-9a-fA-F-]{36})\\)[^()]*$"));
    const QString uuid = re.match(nmcliOutput.trimmed()).captured(1);
    return isUuid(uuid) ? uuid : QString();
}

bool isProxyHost(const QString &host)
{
    static const QRegularExpression re(QRegularExpression::anchoredPattern(QStringLiteral("[A-Za-z0-9]([A-Za-z0-9-]{0,62}[A-Za-z0-9])?(\\.[A-Za-z0-9]([A-Za-z0-9-]{0,62}[A-Za-z0-9])?)*")));
    return host.size() <= 253 && re.match(host).hasMatch();
}

bool isProxyPort(int port)
{
    return port >= 1 && port <= 65535;
}

bool isProxyScript(const QString &url)
{
    if (url.size() > 1024 || std::any_of(url.cbegin(), url.cend(), [](QChar c) { return c.unicode() <= 0x20 || c.unicode() > 0x7e || c == QLatin1Char('\'') || c == QLatin1Char('"') || c == QLatin1Char('\\') || c == QLatin1Char('$') || c == QLatin1Char('`'); }))
        return false;
    const QUrl u(url, QUrl::StrictMode);
    return u.isValid() && (u.scheme() == QLatin1String("http") || u.scheme() == QLatin1String("https")) && !u.host().isEmpty() && u.userInfo().isEmpty();
}

bool isProxyException(const QString &entry)
{
    static const QRegularExpression re(QRegularExpression::anchoredPattern(QStringLiteral("(\\*?\\.)?[A-Za-z0-9][A-Za-z0-9.-]{0,252}(/[0-9]{1,2})?|[0-9A-Fa-f:]{2,39}(/[0-9]{1,3})?")));
    return re.match(entry).hasMatch();
}

bool isPortalAppId(const QString &s)
{
    static const QRegularExpression re(QRegularExpression::anchoredPattern(QStringLiteral("[A-Za-z0-9_][A-Za-z0-9_.+-]{0,254}")));
    return re.match(s).hasMatch() && !s.contains(QLatin1String(".."));
}

bool isPortalToken(const QString &s)
{
    // xdg-desktop-portal's own rule (xdp-session-persistence.c, restore token valid): xdp_is_valid_token, [A-Za-z0-9_]+ (its
    // tokens are base64 of 16 random bytes with + and / made _, so one in 32 begins with _), or a legacy UUID.
    static const QRegularExpression re(QRegularExpression::anchoredPattern(QStringLiteral("[A-Za-z0-9_]{1,128}")));
    return re.match(s).hasMatch() || isUuid(s);
}

QList<Mount> parseMounts(const QByteArray &text)
{
    // fstab(5) escaping: \ooo (three octal digits) for a space, a tab, a newline or a backslash.
    const auto unescape = [](const QByteArray &field) {
        QByteArray out;
        for (qsizetype i = 0; i < field.size(); ++i) {
            if (field.at(i) == '\\' && i + 3 < field.size()) {
                const QByteArray digits = field.mid(i + 1, 3);
                bool ok = digits.size() == 3;
                for (const char c : digits)
                    ok = ok && c >= '0' && c <= '7';
                if (ok) {
                    out.append(char(digits.toInt(nullptr, 8)));
                    i += 3;
                    continue;
                }
            }
            out.append(field.at(i));
        }
        return QString::fromUtf8(out);
    };
    QList<Mount> out;
    for (const QByteArray &line : text.split('\n')) {
        const QList<QByteArray> f = line.simplified().split(' ');
        if (f.size() >= 3 && !f.at(0).isEmpty())
            out.append({unescape(f.at(0)), unescape(f.at(1)), unescape(f.at(2))});
    }
    return out;
}

bool isLocalVolume(const QString &device, const QString &type)
{
    static const QStringList virtualTypes{QStringLiteral("tmpfs"), QStringLiteral("devtmpfs"), QStringLiteral("proc"), QStringLiteral("sysfs"),
                                          QStringLiteral("overlay"), QStringLiteral("squashfs"), QStringLiteral("efivarfs"), QStringLiteral("ramfs"),
                                          QStringLiteral("autofs"), QStringLiteral("cgroup2"), QStringLiteral("debugfs")};
    if (type.startsWith(QLatin1String("fuse")) || virtualTypes.contains(type))
        return false;
    return device.startsWith(QLatin1String("/dev/")) || type == QLatin1String("zfs");
}

QString mountPointOf(const QList<Mount> &mounts, const QString &path)
{
    QString best;
    for (const Mount &m : mounts) {
        const bool holds = m.mountPoint == QLatin1String("/") || path == m.mountPoint || path.startsWith(m.mountPoint + QLatin1Char('/'));
        if (holds && m.mountPoint.size() > best.size())
            best = m.mountPoint;
    }
    return best;
}

QString xdgHome(const QString &value, const QString &fallback)
{
    return value.startsWith(QLatin1Char('/')) ? QDir::cleanPath(value) : fallback;
}

QStringList xdgDirs(const QString &value, const QString &fallback)
{
    QStringList out;
    for (const QString &d : value.split(QLatin1Char(':'), Qt::SkipEmptyParts)) {
        if (d.startsWith(QLatin1Char('/')))
            out << QDir::cleanPath(d);
    }
    return out.isEmpty() && value != fallback ? xdgDirs(fallback, fallback) : out;
}

bool isReadOnlyQuery(const QStringList &argv)
{
    if (argv.isEmpty())
        return false;
    const QString &program = argv.first();
    const QStringList args = argv.mid(1);
    // Wi-Fi and Bluetooth are not commands any more: they go over D-Bus (systembus.h, whose own guard allows only reads in a dev
    // session). nmcli and bluetoothctl are therefore neither queries nor actions here.
    // Sound pane: the devices, and their PipeWire node names (the Type column).
    if (program == QLatin1String("wpctl"))
        return args == QStringList{"status"} || args == QStringList{QStringLiteral("status"), QStringLiteral("-n")}
            // The level of one app that plays, by its node's number.
            || (args.size() == 2 && args.at(0) == QLatin1String("get-volume")
                && QRegularExpression(QRegularExpression::anchoredPattern(QStringLiteral("[0-9]{1,9}"))).match(args.at(1)).hasMatch());
    // The output a processing one feeds (Omarchy 4.6's tool, read in full: pactl and pw-link lists, EasyEffects' own setting; it
    // writes nothing).
    if (program == QLatin1String("omarchy-audio-output-sink"))
        return args.isEmpty();
    // About (Backend::query): package versions and graphics adapters. Storage pane: the installed packages' sizes (pacman -Qi).
    if (program == QLatin1String("pacman"))
        return args == QStringList{QStringLiteral("-Qi")}
            || (args.size() == 2 && args.at(0) == QLatin1String("-Q")
                && (args.at(1) == QLatin1String("hyprland") || args.at(1) == QLatin1String("quickshell") || args.at(1) == QLatin1String("quickshell-git")));
    // Network > Proxy: the session's proxy settings, every key with its value.
    if (program == QLatin1String("gsettings"))
        return args == QStringList{QStringLiteral("list-recursively"), QStringLiteral("org.gnome.system.proxy")};
    // General > Fonts: the fonts of one width, and the one in use (Omarchy's two lists of fontconfig; they write nothing).
    if (program == QLatin1String("omarchy-font-list") || program == QLatin1String("omarchy-font-current"))
        return args.isEmpty();
    // Updates > Firmware: what fwupd already knows (it asks nothing of the network and changes nothing).
    if (program == QLatin1String("fwupdmgr"))
        return args == QStringList{QStringLiteral("get-updates"), QStringLiteral("--json"), QStringLiteral("--no-metadata-check"), QStringLiteral("--no-unreported-check")};
    // Users > Add Account…: the languages this computer has (their locales are made).
    if (program == QLatin1String("locale"))
        return args == QStringList{QStringLiteral("-a")};
    // Sharing > Share the Connection: the devices that joined (nl80211's list of an access point's stations; anyone may read it).
    if (program == QLatin1String("iw")) {
        static const QRegularExpression name(QRegularExpression::anchoredPattern(QStringLiteral("[A-Za-z0-9_][A-Za-z0-9_.-]{0,14}")));
        return args.size() == 4 && args.at(0) == QLatin1String("dev") && name.match(args.at(1)).hasMatch() && args.at(2) == QLatin1String("station") && args.at(3) == QLatin1String("dump");
    }
    if (program == QLatin1String("lspci"))
        return args.isEmpty();
    // Keyboard: the shortcuts the session has. Keyboard, Mouse, Trackpad: the input options in force (InputOverride.js QUERY, word for word).
    if (program == QLatin1String("hyprctl"))
        return args == QStringList{QStringLiteral("binds"), QStringLiteral("-j")}
            || args == QStringList{QStringLiteral("-j"), QStringLiteral("--batch"),
                                   QStringLiteral("getoption input:kb_layout;getoption input:kb_variant;getoption input:repeat_rate;getoption input:repeat_delay;" // i18n-ignore
                                                  "getoption input:sensitivity;getoption input:natural_scroll;getoption input:left_handed;getoption input:touchpad:natural_scroll;" // i18n-ignore
                                                  "getoption input:touchpad:tap_to_click;getoption input:touchpad:clickfinger_behavior")}; // i18n-ignore
    // Desktop & Dock > Default Apps > Terminal: the terminal the session opens (xdg-terminal-exec prints the desktop id it would
    // start, and starts nothing).
    if (program == QLatin1String("xdg-terminal-exec"))
        return args == QStringList{QStringLiteral("--print-id")};
    // Storage pane: the size of the user's folders.
    if (program == QLatin1String("du"))
        return isFolderSizeQuery(args);
    // Battery: the power profiles this machine offers (Omarchy's list of power-profiles-daemon's).
    if (program == QLatin1String("omarchy-powerprofiles-list"))
        return args.isEmpty();
    // Appearance > Terminal and Developer Apps (ADR-0045 OC-11): Omarchy's theme names (two `find` listings of its theme
    // folders, sorted and capitalised; it writes nothing).
    if (program == QLatin1String("omarchy-theme-list"))
        return args.isEmpty();
    // The same names with each theme's own mode, and Omarchy's current one: Grassfield's helper reads the themes' files and prints.
    if (program == QLatin1String("/usr/lib/grassfield/grassfield-terminal-theme"))
        return args == QStringList{QStringLiteral("list")};
    // Printers (ADR-0030): the queues with their state, description and location; the default (the user's first); the device
    // URIs; what cupsd and DNS-SD find (Add Printer); one queue's options (its paper sizes). `lpoptions -p <queue> -l` lists,
    // it changes nothing; any other lpoptions form may write and is an action.
    if (program == QLatin1String("lpstat"))
        return args == QStringList{QStringLiteral("-l"), QStringLiteral("-p")} || args == QStringList{QStringLiteral("-d")}
            || args == QStringList{QStringLiteral("-v")} || args == QStringList{QStringLiteral("-a")}
            || args == QStringList{QStringLiteral("-l"), QStringLiteral("-e")};
    // A queue's waiting documents with their names (`lpstat -o` has none): `lpq` only lists.
    if (program == QLatin1String("lpq"))
        return args.size() == 3 && args.at(0) == QLatin1String("-l") && args.at(1) == QLatin1String("-P") && isPrinterName(args.at(2));
    if (program == QLatin1String("lpoptions"))
        return args.size() == 3 && args.at(0) == QLatin1String("-p") && isPrinterName(args.at(1)) && args.at(2) == QLatin1String("-l");
    // Software Update (ADR-0033 c.3): the channel, which grassfield-channel-set prints with no argument (read-only: it reads
    // pacman.conf, the included file and the build's repository.conf). The installed file, never one found on PATH.
    // `hold-state` (ADR-0041 step 2a) is its other read-only question: pacman -Q of the local database and the build's record.
    if (program == QLatin1String("/usr/lib/grassfield/grassfield-channel-set"))
        return args.isEmpty() || args == QStringList{QStringLiteral("hold-state")};
    // General > At the Next Login: the session this person's next login opens, printed (it reads their own choice file).
    if (program == QLatin1String("/usr/lib/grassfield/grassfield-login"))
        return args == QStringList{QStringLiteral("get")};
    // Software Update: how many of Omarchy's migrations are still pending (a number; it reads Omarchy's markers and writes nothing).
    if (program == QLatin1String("/usr/lib/grassfield/grassfield-migrate-notify"))
        return args == QStringList{QStringLiteral("--pending")};
    // ADR-0045 (OC-6, OC-9, OC-10): Omarchy's own checks, each read in full (v4.0.6) and found to write nothing, so a dev
    // session may run them too; no argument comes from the page.
    //   omarchy-hw-fingerprint         exit status 0 when a USB fingerprint reader is there (it reads sysfs only)
    //   omarchy-hibernation-available  exit status 0 when hibernation is set up (it reads /sys/power/image_size and /proc/swaps
    //                                  and tests that /etc/mkinitcpio.conf.d/omarchy_resume.conf exists)
    // (omarchy-network-qr --meta writes nothing either, but its answer encodes the Wi-Fi password: isPrivateQuery, never here.)
    if (program == QLatin1String("omarchy-hw-fingerprint") || program == QLatin1String("omarchy-hibernation-available"))
        return args.isEmpty();
    // Privacy & Security > Disk Encryption (ADR-0045 OC-8): the block devices as JSON, with what holds each mount point.
    if (program == QLatin1String("lsblk"))
        return args == QStringList{QStringLiteral("-J"), QStringLiteral("-o"), QStringLiteral("NAME,TYPE,FSTYPE,MOUNTPOINTS")};
    // Windows > Compositor Extension: whether a build matches the installed Hyprland (it reads stamps and versions, and runs nothing).
    if (program == QLatin1String("/usr/lib/grassfield/grassfield-compositor-rebuild"))
        return args == QStringList{QStringLiteral("--status")};
    // Displays > Night Light: hyprsunset's temperature, read (packaging/bin/grassfield-nightshift, the shell's own helper).
    if (program == QLatin1String("grassfield-nightshift"))
        return args == QStringList{QStringLiteral("status")};
    // omarchy-language is not a query: a dev session never runs a script nobody here has read (ADR-0019), and the owner's
    // Omarchy 4.0.4 does not ship it. Language & Region reads it only in a real session, and only when it is installed.
    // Nor is `timeout -k 2 12 omarchy-brightness-display-ddc <connector>` (Displays: an external display's level, ADR-0045 OC-4). It
    // changes no setting and no display (a DDC/CI read of the brightness), but it writes its own cache under $XDG_RUNTIME_DIR and
    // probes every i2c bus of the machine the first time (ddcutil detect), and a dev session's outputs are the nested
    // compositor's, which no display answers for: a dev session never asks the owner's displays (Displays shows no slider there).
    return false;
}

bool isPrivateQuery(const QStringList &argv)
{
    // omarchy-network-qr --meta: the current Wi-Fi network's QR code as a matrix of 0 and 1 after one "meta" line (nmcli reads,
    // the secret through NetworkManager's own permission check, then qrencode); without an interface argument Omarchy picks the
    // device of the default route, else the first connected Wi-Fi device, and its meta line names the network it encoded.
    return argv == QStringList{QStringLiteral("omarchy-network-qr"), QStringLiteral("--meta")};
}

bool isEmptyAnswer(const QStringList &argv, int exitCode, const QByteArray &errors)
{
    return exitCode == 1 && !argv.isEmpty() && argv.first() == QLatin1String("lpstat") && errors.trimmed().endsWith("No destinations added."); // i18n-ignore: CUPS's words in the C locale
}

bool isPrintJobId(const QString &id)
{
    const qsizetype dash = id.lastIndexOf(QLatin1Char('-'));
    static const QRegularExpression number(QRegularExpression::anchoredPattern(QStringLiteral("[1-9][0-9]{0,8}")));
    return dash > 0 && isPrinterName(id.left(dash)) && number.match(id.mid(dash + 1)).hasMatch();
}

bool isPrinterName(const QString &name)
{
    static const QRegularExpression re(QRegularExpression::anchoredPattern(QStringLiteral("[A-Za-z0-9_.+@][A-Za-z0-9_.+@-]{0,126}")));
    return re.match(name).hasMatch();
}

bool isPaperKeyword(const QString &keyword)
{
    static const QRegularExpression re(QRegularExpression::anchoredPattern(QStringLiteral("[A-Za-z0-9][A-Za-z0-9._-]{0,39}")));
    return re.match(keyword).hasMatch() && !keyword.startsWith(QLatin1String("Custom."));
}

bool isPrinterUri(const QString &uri)
{
    if (uri.size() > 1024)
        return false;
    for (const QChar c : uri) {
        if (c.isSpace() || c.unicode() < 0x20 || c.unicode() == 0x7f || c.category() == QChar::Other_Format)
            return false;
    }
    static const QRegularExpression re(QRegularExpression::anchoredPattern(QStringLiteral("(dnssd|ipp|ipps|ippusb)://[^/?#][^#]*")));
    return re.match(uri).hasMatch();
}

bool isFolderSizeQuery(const QStringList &args)
{
    // du -s -x --block-size=1 -- <1 to 16 folders of the user's home>: sizes only, never across file systems.
    const QStringList head{QStringLiteral("-s"), QStringLiteral("-x"), QStringLiteral("--block-size=1"), QStringLiteral("--")};
    if (args.size() < head.size() + 1 || args.size() > head.size() + 16 || args.mid(0, head.size()) != head)
        return false;
    const QString home = QDir::cleanPath(QDir::homePath());
    for (const QString &path : args.mid(head.size())) {
        if (!path.startsWith(QLatin1Char('/')) || path.contains(QLatin1String("/..")) || path.contains(QLatin1String("/./")) || path.size() > 4096)
            return false;
        for (const QChar c : path) {
            if (c.unicode() <= 0x1f || c.unicode() == 0x7f)
                return false;
        }
        if (QDir::cleanPath(path) != path || !(path == home || path.startsWith(home + QLatin1Char('/'))))
            return false;
    }
    return true;
}

bool isLanguageCode(const QString &code)
{
    static const QRegularExpression re(QRegularExpression::anchoredPattern(QStringLiteral("[a-z]{2,3}(-[A-Za-z]{2,4})?")));
    return re.match(code).hasMatch();
}

namespace {

// The real location of a path that may not exist: the longest existing prefix is canonicalised (symlinks and ".." resolved
// by the file system), the rest is appended. "" when it cannot be resolved or the rest holds "..".
QString resolvedPath(const QString &path)
{
    QString prefix = path;
    QStringList rest;
    while (!QFileInfo::exists(prefix)) {
        // A symlink that leads nowhere is not a missing name: where it would lead is unknown.
        if (QFileInfo(prefix).isSymLink())
            return QString();
        const int i = prefix.lastIndexOf(QLatin1Char('/'));
        if (i <= 0) {
            // The first component is missing too (it must not be dropped: /nonexistent/<root>/.dev/x is not <root>/.dev/x).
            rest.prepend(prefix.mid(i + 1));
            prefix = QStringLiteral("/");
            break;
        }
        rest.prepend(prefix.mid(i + 1));
        prefix = prefix.left(i);
    }
    QStringList tail;
    for (const QString &r : std::as_const(rest)) {
        if (r == QLatin1String(".."))
            return QString();
        if (!r.isEmpty() && r != QLatin1String("."))
            tail << r;
    }
    const QString base = QFileInfo(prefix).canonicalFilePath();
    if (base.isEmpty())
        return QString();
    return tail.isEmpty() ? base : QDir::cleanPath(base + QLatin1Char('/') + tail.join(QLatin1Char('/')));
}

// An absolute path without control characters, at most 4096 bytes; in a dev session under <devRoot>/.dev.
bool wallpaperPathOk(const QString &path, const QString &devRoot)
{
    if (!path.startsWith(QLatin1Char('/')) || path.toUtf8().size() > 4096)
        return false;
    for (const QChar c : path) {
        const ushort u = c.unicode();
        if (u <= 0x1f || (u >= 0x7f && u <= 0x9f) || u == 0x061c || u == 0x200e || u == 0x200f || u == 0x2028 || u == 0x2029 || (u >= 0x202a && u <= 0x202e) || (u >= 0x2066 && u <= 0x2069))
            return false;
    }
    if (devRoot.isEmpty())
        return true;
    // By the real location, not by the text: a symlink inside .dev (or "link/..") must not lead out of it.
    const QString dev = QFileInfo(devRoot + QStringLiteral("/.dev")).canonicalFilePath();
    const QString real = resolvedPath(path);
    return !dev.isEmpty() && !real.isEmpty() && (real == dev || real.startsWith(dev + QLatin1Char('/')));
}

// A decimal number within [min, max], at most 6 characters.
bool numberIn(const QString &s, int min, int max)
{
    if (s.isEmpty() || s.size() > 6)
        return false;
    for (const QChar c : s) {
        if (c < QLatin1Char('0') || c > QLatin1Char('9'))
            return false;
    }
    const int n = s.toInt();
    return n >= min && n <= max;
}

} // namespace

bool isAutostartWrite(const QString &path, const QString &autostartDir, const QString &devRoot, bool dev)
{
    static const QRegularExpression name(QRegularExpression::anchoredPattern(QStringLiteral("[A-Za-z0-9._+-]{1,200}\\.desktop")));
    // An absolute path already clean: "link/../autostart" would read as the folder in text while the kernel resolves the ".."
    // through the link (counter-review of 2026-10-26).
    if (!path.startsWith(QLatin1Char('/')) || QDir::cleanPath(path) != path)
        return false;
    const QFileInfo file(path);
    if (autostartDir.isEmpty() || file.path() != QDir::cleanPath(autostartDir) || !name.match(file.fileName()).hasMatch())
        return false;
    if (file.isSymLink())
        return false;
    if (!dev)
        return true;
    // By the folder's real location, not its text: a symlink inside .dev must not lead a write out of it.
    const QString devDir = devRoot.isEmpty() ? QString() : QFileInfo(devRoot + QStringLiteral("/.dev")).canonicalFilePath();
    const QString real = resolvedPath(QDir::cleanPath(autostartDir));
    return !devDir.isEmpty() && !real.isEmpty() && (real == devDir || real.startsWith(devDir + QLatin1Char('/')));
}

bool isDefaultAppsWrite(const QString &path, const QString &configDir, const QString &stateDir, const QString &devRoot, bool dev)
{
    if (!path.startsWith(QLatin1Char('/')) || QDir::cleanPath(path) != path)
        return false;
    const QFileInfo file(path);
    QString dir;
    if (!configDir.isEmpty() && path == QDir::cleanPath(configDir) + QStringLiteral("/grassfield-mimeapps.list"))
        dir = configDir;
    else if (!configDir.isEmpty() && path == QDir::cleanPath(configDir) + QStringLiteral("/grassfield-xdg-terminals.list"))
        dir = configDir; // Default Apps > Terminal (owner report 2026-11-22)
    else if (!stateDir.isEmpty() && path == QDir::cleanPath(stateDir) + QStringLiteral("/default-apps.state"))
        dir = stateDir;
    else
        return false;
    if (file.isSymLink())
        return false;
    if (!dev)
        return true;
    const QString devDir = devRoot.isEmpty() ? QString() : QFileInfo(devRoot + QStringLiteral("/.dev")).canonicalFilePath();
    // The folder may not exist yet (the first write makes it): the nearest existing parent decides, by its real location.
    QString probe = QDir::cleanPath(dir);
    while (!probe.isEmpty() && probe != QStringLiteral("/") && !QFileInfo::exists(probe))
        probe = QFileInfo(probe).path();
    const QString real = resolvedPath(probe);
    return !devDir.isEmpty() && !real.isEmpty() && (real == devDir || real.startsWith(devDir + QLatin1Char('/')));
}

bool isIconFile(const QString &path)
{
    static const QRegularExpression raster(QRegularExpression::anchoredPattern(QStringLiteral(".+\\.(png|xpm|jpe?g)")),
                                           QRegularExpression::CaseInsensitiveOption);
    if (!path.startsWith(QLatin1Char('/')) || QDir::cleanPath(path) != path || !raster.match(path).hasMatch())
        return false;
    const QFileInfo info(path);
    return info.isFile() && info.size() <= 1024 * 1024;
}

bool namesWallpaperTool(const QString &program)
{
    return program == QLatin1String("grassfield-wallpaper") || program.endsWith(QLatin1String("/grassfield-wallpaper"));
}

bool isWallpaperQuery(const QStringList &argv, const WallpaperContext &ctx)
{
    if (argv.size() < 2 || ctx.tool.isEmpty() || !ctx.tool.startsWith(QLatin1Char('/')) || argv.first() != ctx.tool)
        return false;
    const QString &sub = argv.at(1);
    if (sub == QLatin1String("formats"))
        return argv.size() == 2;
    if (sub == QLatin1String("list"))
        return argv.size() == 6 && argv.at(2) == QLatin1String("--max") && numberIn(argv.at(3), 1, 500) && argv.at(4) == QLatin1String("--")
            && wallpaperPathOk(argv.at(5), ctx.devRoot);
    if (sub == QLatin1String("thumb"))
        return argv.size() == 8 && argv.at(2) == QLatin1String("--width") && numberIn(argv.at(3), 16, 1024) && argv.at(4) == QLatin1String("--out")
            && !ctx.cacheDir.isEmpty() && argv.at(5) == ctx.cacheDir + QStringLiteral("/thumbs") && argv.at(6) == QLatin1String("--")
            && wallpaperPathOk(argv.at(7), ctx.devRoot);
    return false;
}

// Settings > Windows > Repair: the compositor extension built for the installed Hyprland, as the person, into their own cache, and
// loaded into the running session when it is the one it was built for (packaging/arch/grassfield-compositor-rebuild).
static const QString kExtensionTool = QStringLiteral("/usr/lib/grassfield/grassfield-compositor-rebuild");
static bool isExtensionRepair(const QStringList &argv)
{
    return argv == QStringList{kExtensionTool, QStringLiteral("--session")};
}

bool isActionProgram(const QString &program)
{
    return program == QLatin1String("wpctl") || program == QLatin1String("xdg-open") || program == QLatin1String("omarchy-language")
        || program == QLatin1String("omarchy-powerprofiles-set") || program == QLatin1String("brightnessctl") || program == QLatin1String("lpoptions")
        || program == QLatin1String("lp") || program == QLatin1String("cancel") || program == QLatin1String("timeout") || program == QLatin1String("/usr/lib/grassfield/grassfield-channel-set")
        || program == QLatin1String("/usr/lib/grassfield/grassfield-report") || program == QLatin1String("/usr/lib/grassfield/grassfield-login")
        || program == QLatin1String("pw-play") || program == QLatin1String("grassfield-nightshift") || program == QLatin1String("gio")
        || program == QLatin1String("busctl") || program == QLatin1String("fwupdmgr") || program == QLatin1String("omarchy-font-set")
        || program == QLatin1String("omarchy-device-touchpad");
}

bool isSoundPreview(const QStringList &argv)
{
    // Settings > Sound's alert previews (ADR-0047 B-4; ui/Grassfield/Ui/SoundEffects.js previewArgv): one of Grassfield's own
    // alert sounds at a stream volume of 0.000 to 1.000, through the default output or one PipeWire node named like the
    // schema's sound.effectsOutput:
    //   pw-play --media-role Notification --volume <v> [--target <node>] -- /usr/share/sounds/grassfield/stereo/grassfield-alert-<id>.wav
    static const QRegularExpression volume(QRegularExpression::anchoredPattern(QStringLiteral("0\\.[0-9]{3}|1\\.000")));
    static const QRegularExpression node(QRegularExpression::anchoredPattern(QStringLiteral("[A-Za-z0-9_][A-Za-z0-9_.:@+-]{0,254}")));
    static const QRegularExpression file(QRegularExpression::anchoredPattern(
        QStringLiteral("/usr/share/sounds/grassfield/stereo/grassfield-alert-(meadow|dewdrop|reed|lantern|ember|thistle)\\.wav")));
    if (argv.size() != 7 && argv.size() != 9)
        return false;
    if (argv.at(0) != QLatin1String("pw-play") || argv.at(1) != QLatin1String("--media-role") || argv.at(2) != QLatin1String("Notification")
        || argv.at(3) != QLatin1String("--volume") || !volume.match(argv.at(4)).hasMatch())
        return false;
    int i = 5;
    if (argv.size() == 9) {
        if (argv.at(5) != QLatin1String("--target") || !node.match(argv.at(6)).hasMatch())
            return false;
        i = 7;
    }
    return argv.at(i) == QLatin1String("--") && file.match(argv.at(i + 1)).hasMatch();
}

bool isBacklightName(const QString &name)
{
    static const QRegularExpression re(QRegularExpression::anchoredPattern(QStringLiteral("[A-Za-z0-9_.:][A-Za-z0-9_.:-]{0,63}")));
    return re.match(name).hasMatch();
}

bool isConnectorName(const QString &name)
{
    static const QRegularExpression re(QRegularExpression::anchoredPattern(QStringLiteral("[A-Za-z][A-Za-z-]{0,23}-[0-9]{1,4}")));
    return re.match(name).hasMatch();
}

bool isDisplayTrialId(const QString &id)
{
    static const QRegularExpression re(QRegularExpression::anchoredPattern(QStringLiteral("[A-Za-z0-9]{1,32}")));
    return re.match(id).hasMatch();
}

// What a line names a display by: desc:<description> or output:<connector>.
static bool isDisplayKey(const QString &key)
{
    if (!key.startsWith(QLatin1String("desc:")))
        return key.startsWith(QLatin1String("output:")) && isConnectorName(key.mid(7));
    const QString desc = key.mid(5);
    return !desc.isEmpty() && desc.toUtf8().size() <= 160
        && std::none_of(desc.cbegin(), desc.cend(), [](QChar c) { return c.unicode() < 0x20 || c.unicode() == 0x7f; });
}

bool isDisplayLine(const QString &line)
{
    const QStringList f = line.split(QLatin1Char('\t'));
    // A display turned off, or one that shows what another one shows (ADR-0081; packaging/bin/grassfield-display-use).
    if (f.at(0) == QLatin1String("#use"))
        return (f.size() == 3 && f.at(1) == QLatin1String("off") && isDisplayKey(f.at(2)))
            || (f.size() == 4 && f.at(1) == QLatin1String("mirror") && isDisplayKey(f.at(2)) && isDisplayKey(f.at(3)) && f.at(2) != f.at(3));
    // A display's colour profile (config/hypr/grassfield/displays.lua gives it to Hyprland).
    if (f.at(0) == QLatin1String("#icc"))
        return f.size() == 3 && isDisplayKey(f.at(1)) && colorprofiles::isProfilePath(f.at(2));
    if (f.size() != 6 || f.at(0) != QLatin1String("v1") || !isDisplayKey(f.at(1)))
        return false;
    if (f.at(2) != QLatin1String("preferred")) {
        static const QRegularExpression mode(QRegularExpression::anchoredPattern(QStringLiteral("([0-9]{1,5})x([0-9]{1,5})@([0-9]{1,4})(\\.[0-9]{1,3})?")));
        const QRegularExpressionMatch m = mode.match(f.at(2));
        if (!m.hasMatch())
            return false;
        const int w = m.captured(1).toInt(), h = m.captured(2).toInt();
        const double hz = (m.captured(3) + m.captured(4)).toDouble();
        if (w < 1 || w > 16384 || h < 1 || h > 16384 || hz < 1 || hz > 1000)
            return false;
    }
    static const QRegularExpression pos(QRegularExpression::anchoredPattern(QStringLiteral("(-?[0-9]{1,5})x(-?[0-9]{1,5})")));
    const QRegularExpressionMatch p = pos.match(f.at(3));
    if (!p.hasMatch() || std::abs(p.captured(1).toInt()) > 32768 || std::abs(p.captured(2).toInt()) > 32768)
        return false;
    static const QRegularExpression scale(QRegularExpression::anchoredPattern(QStringLiteral("[0-9](\\.[0-9]{1,6})?")));
    if (!scale.match(f.at(4)).hasMatch())
        return false;
    const double sc = f.at(4).toDouble();
    if (sc < 0.5 || sc > 4)
        return false;
    static const QRegularExpression transform(QRegularExpression::anchoredPattern(QStringLiteral("[0-7]")));
    return transform.match(f.at(5)).hasMatch();
}

bool asksForPassword(const QStringList &argv)
{
    return !argv.isEmpty() && (argv.first() == QLatin1String("omarchy-language") || argv.first() == QLatin1String("/usr/lib/grassfield/grassfield-channel-set"));
}

bool runsAlone(const QStringList &argv)
{
    // The makers' firmware list and the terminal's font: a few seconds, during which the page says so and the button rests.
    return asksForPassword(argv) || isExtensionRepair(argv) || (!argv.isEmpty() && (argv.first() == QLatin1String("fwupdmgr") || argv.first() == QLatin1String("omarchy-font-set")));
}

int actionTimeoutMs(const QStringList &argv, int requested)
{
    constexpr int kPromptMs = 130000;
    // The diagnostic report runs a few read-only commands with their own timeouts (10 s each, the journal 20 s).
    constexpr int kReportMs = 90000;
    if (!argv.isEmpty() && argv.first() == QLatin1String("/usr/lib/grassfield/grassfield-report"))
        return std::max(requested, kReportMs);
    // fwupd starts first, then fetches the makers' list.
    constexpr int kFirmwareMs = 60000;
    if (!argv.isEmpty() && argv.first() == QLatin1String("fwupdmgr"))
        return std::max(requested, kFirmwareMs);
    // The configure and the build have 15 minutes each (the tool's own limits): it ends by itself before this.
    constexpr int kRepairMs = 31 * 60 * 1000;
    if (isExtensionRepair(argv))
        return std::max(requested, kRepairMs);
    return asksForPassword(argv) ? std::max(requested, kPromptMs) : requested;
}

bool isRevealInFiles(const QStringList &argv, const QString &home)
{
    const bool selects = argv.size() == 4 && argv.at(1) == QLatin1String("--select");
    if (!(argv.size() == 3 || selects) || argv.at(0) != QLatin1String("/usr/bin/grassfield-files") || argv.at(argv.size() - 2) != QLatin1String("--"))
        return false;
    const QString &folder = argv.last();
    // Storage > Trash.
    if (!selects && folder == QLatin1String("trash:/"))
        return true;
    const QString h = QDir::cleanPath(home);
    if (!h.startsWith(QLatin1Char('/')) || h == QLatin1String("/") || folder.size() > 4096 || QDir::cleanPath(folder) != folder)
        return false;
    for (const QChar c : folder) {
        if (c.category() == QChar::Other_Control || c.category() == QChar::Other_Format)
            return false;
    }
    return (folder == h && !selects) || folder.startsWith(h + QLatin1Char('/'));
}

// Sharing > the way of the shared connection through ufw (Setups.js sharedRules): each command adds or takes away one of three rules, which
// name the card that shares, the interface that has the internet and the addresses NetworkManager gives the devices. Interface names are
// plain words, so nothing else can be said in that terminal.
static bool isSharedConnectionRules(const QString &command)
{
    static const QString name = QStringLiteral("[A-Za-z0-9_][A-Za-z0-9_.-]{0,14}");
    static const QString mark = QStringLiteral(" comment grassfield-shared-connection"); // i18n-ignore: a command
    static const QString in = QStringLiteral("allow in on ") + name + QStringLiteral(" (?:proto udp to any port 67|from 10\\.42\\.0\\.0/16 to any port 53)"); // i18n-ignore: a command
    static const QString through = QStringLiteral("allow in on ") + name + QStringLiteral(" out on ") + name + QStringLiteral(" from 10\\.42\\.0\\.0/16"); // i18n-ignore: a command
    static const QRegularExpression rule(QRegularExpression::anchoredPattern(QStringLiteral("sudo ufw (?:%1%3|route %2%3|delete %1|route delete %2)").arg(in, through, mark)));
    const QStringList commands = command.split(QStringLiteral(" && "));
    return commands.size() <= 32 && std::all_of(commands.cbegin(), commands.cend(), [](const QString &c) { return rule.match(c).hasMatch(); });
}

bool isLaunch(const QStringList &argv)
{
    // Accessibility > Screen Reader > Orca Settings…: Orca's own preferences window.
    if (argv == QStringList{QStringLiteral("orca"), QStringLiteral("--setup")})
        return true;
    // The apps Settings leads to where Grassfield has none of its own (General.js HELPER_APPS: backup, scan, mail and calendars, another
    // computer's screen): opened without an argument, or their page in the Store.
    static const QList<QPair<QString, QString>> helpers{{QStringLiteral("deja-dup"), QStringLiteral("org.gnome.DejaDup")}, {QStringLiteral("simple-scan"), QStringLiteral("org.gnome.SimpleScan")},
                                                        {QStringLiteral("thunderbird"), QStringLiteral("net.thunderbird.Thunderbird")}, {QStringLiteral("remmina"), QStringLiteral("org.remmina.Remmina")}};
    if (std::any_of(helpers.cbegin(), helpers.cend(), [&](const QPair<QString, QString> &app) {
            return argv == QStringList{app.first} || argv == QStringList{QStringLiteral("grassfield-store"), QStringLiteral("--page=app:") + app.second};
        }))
        return true;
    static const QString sessionEnd = QStringLiteral("/usr/lib/grassfield/grassfield-session-end");
    // Language & Region > the apps' translations: the Store opens its own sheet, which asks (docs/specs/store.md SR14b).
    if (argv == QStringList{QStringLiteral("grassfield-store"), QStringLiteral("--page=translations")})
        return true;
    // The Omarchy commands Settings opens in Omarchy's floating terminal, each alone after the launcher (ADR-0033 U11, U28;
    // ADR-0045 OC-0.4: the argv of Omarchy's own menu, default/omarchy/omarchy-menu.jsonc, where it has one).
    static const QStringList inTerminal{QStringLiteral("omarchy-update"),
                                        QStringLiteral("omarchy-migrate"),
                                        QStringLiteral("omarchy-setup-security-fingerprint"),
                                        QStringLiteral("omarchy-remove-security-fingerprint"),
                                        QStringLiteral("omarchy-setup-security-fido2"),
                                        QStringLiteral("omarchy-remove-security-fido2"),
                                        QStringLiteral("omarchy-setup-security-sshd"),
                                        QStringLiteral("omarchy-drive-password"),
                                        QStringLiteral("omarchy-hibernation-setup"),
                                        QStringLiteral("omarchy-hibernation-remove"),
                                        QStringLiteral("omarchy-voxtype-install"),
                                        QStringLiteral("omarchy-voxtype-remove"),
                                        // Omarchy 4.5 renamed the two (the old names are gone there; Setups.js picks the installed one).
                                        QStringLiteral("omarchy-install-dictation-voxtype"),
                                        QStringLiteral("omarchy-remove-dictation-voxtype"),
                                        // Windows > Compositor Extension: what grassfield-compositor-rebuild builds with (the
                                        // package's optional dependencies), installed by Omarchy's own command.
                                        QStringLiteral("omarchy-pkg-add cmake gcc make pkgconf hyprwayland-scanner lua wayland-protocols"), // i18n-ignore: a command
                                        // VPN: what an OpenVPN file needs (NetworkManager's plug-in, which brings openvpn).
                                        QStringLiteral("omarchy-pkg-add networkmanager-openvpn"), // i18n-ignore: a command
                                        // Updates > Firmware, System Snapshots: Omarchy's own commands, which ask for the password.
                                        QStringLiteral("omarchy-update-firmware"),
                                        QStringLiteral("omarchy-snapshot create"), // i18n-ignore: a command
                                        QStringLiteral("omarchy-snapshot list"), // i18n-ignore: a command
                                        QStringLiteral("omarchy-snapshot restore"), // i18n-ignore: a command
                                        // Accessibility > Keyboard > On-screen keyboard.
                                        QStringLiteral("omarchy-pkg-add squeekboard"), // i18n-ignore: a command
                                        // Displays > Turn the picture with the computer: what reads the sensor.
                                        QStringLiteral("omarchy-pkg-add iio-sensor-proxy"), // i18n-ignore: a command
                                        // Sharing > Share the Connection: what gives the devices their addresses and names.
                                        QStringLiteral("omarchy-pkg-add dnsmasq"), // i18n-ignore: a command
                                        // Network > Firewall > Turn On…: ufw is installed by Omarchy, and only root starts it.
                                        QStringLiteral("sudo ufw enable"), // i18n-ignore: a command
                                        // Keyboard > Input Sources: Omarchy's Japanese, Chinese and Korean input methods.
                                        QStringLiteral("omarchy-setup-input mozc"), // i18n-ignore: a command
                                        QStringLiteral("omarchy-setup-input pinyin"), // i18n-ignore: a command
                                        QStringLiteral("omarchy-setup-input chewing"), // i18n-ignore: a command
                                        QStringLiteral("omarchy-setup-input cangjie5"), // i18n-ignore: a command
                                        QStringLiteral("omarchy-setup-input hangul"), // i18n-ignore: a command
                                        // Omarchy 4.6 renamed the security setups into one command with flags (Setups.js picks the installed form).
                                        QStringLiteral("omarchy-security-fingerprint --terminal"),
                                        QStringLiteral("omarchy-security-fingerprint --disable"),
                                        QStringLiteral("omarchy-security-fido2"),
                                        QStringLiteral("omarchy-security-fido2 --disable"),
                                        QStringLiteral("omarchy-security-sshd")};
    static const QString updateRun = QStringLiteral("/usr/lib/grassfield/grassfield-update-run");
    return argv == QStringList{updateRun} || argv == QStringList{updateRun, QStringLiteral("--without-grassfield")}
        || argv == QStringList{updateRun, QStringLiteral("--startup-files")}
        || (argv.size() == 2 && argv.at(0) == QLatin1String("omarchy-launch-floating-terminal-with-presentation")
            && (inTerminal.contains(argv.at(1)) || isSharedConnectionRules(argv.at(1))))
        // Dictation's Language Model… (ADR-0045 OC-5): Omarchy's command opens its floating terminal itself (`voxtype setup model`).
        || argv == QStringList{QStringLiteral("omarchy-voxtype-model")}
        || argv == QStringList{sessionEnd, QStringLiteral("logout")} || argv == QStringList{sessionEnd, QStringLiteral("restart")};
}

// busctl to the person's own fcitx5, two methods of its controller: Save, and SetInputMethodGroupInfo with the group's name, its layout
// and one to eight items (a name and a layout, the layout often empty).
bool isInputMethodCall(const QStringList &argv)
{
    static const QStringList controller{QStringLiteral("busctl"), QStringLiteral("--user"), QStringLiteral("call"), QStringLiteral("org.fcitx.Fcitx5"),
                                        QStringLiteral("/controller"), QStringLiteral("org.fcitx.Fcitx.Controller1")};
    static const QRegularExpression name(QRegularExpression::anchoredPattern(QStringLiteral("[A-Za-z0-9][A-Za-z0-9_@.-]{0,63}")));
    if (argv.mid(0, controller.size()) != controller)
        return false;
    const QStringList rest = argv.mid(controller.size());
    if (rest == QStringList{QStringLiteral("Save")})
        return true;
    if (rest.size() < 7 || rest.at(0) != QLatin1String("SetInputMethodGroupInfo") || rest.at(1) != QLatin1String("ssa(ss)"))
        return false;
    // A group is named by the person: any text without control characters, and no option.
    const QString group = rest.at(2);
    if (group.isEmpty() || group.size() > 64 || group.startsWith(QLatin1Char('-'))
        || std::any_of(group.begin(), group.end(), [](QChar c) { return c.category() == QChar::Other_Control || c.category() == QChar::Other_Format; }))
        return false;
    bool number = false;
    const int count = rest.at(4).toInt(&number);
    if (!name.match(rest.at(3)).hasMatch() || !number || count < 1 || count > 8 || rest.at(4) != QString::number(count) || rest.size() != 5 + 2 * count)
        return false;
    for (qsizetype i = 5; i < rest.size(); i += 2) {
        if (!name.match(rest.at(i)).hasMatch() || (!rest.at(i + 1).isEmpty() && !name.match(rest.at(i + 1)).hasMatch()))
            return false;
    }
    return true;
}

bool isAllowedAction(const QStringList &argv)
{
    if (isExtensionRepair(argv))
        return true;
    if (argv.isEmpty() || !isActionProgram(argv.first()))
        return false;
    if (argv.first() == QLatin1String("pw-play"))
        return isSoundPreview(argv);
    // Storage > Trash > Empty…, after its sheet.
    if (argv.first() == QLatin1String("gio"))
        return argv == QStringList{QStringLiteral("gio"), QStringLiteral("trash"), QStringLiteral("--empty")};
    // Keyboard > Input Sources: an input method taken out of fcitx5's group, then the group kept (ui/Grassfield/Ui/InputMethods.js).
    if (argv.first() == QLatin1String("busctl"))
        return isInputMethodCall(argv);
    // Trackpad: Omarchy's own switch of it, on or off (never its toggle: the page says which).
    if (argv.first() == QLatin1String("omarchy-device-touchpad"))
        return argv.size() == 2 && (argv.at(1) == QLatin1String("on") || argv.at(1) == QLatin1String("off"));
    // General > Fonts > Terminal and code: Omarchy's command writes the family in the terminals' files and in fontconfig's "monospace".
    if (argv.first() == QLatin1String("omarchy-font-set")) {
        static const QRegularExpression family(QRegularExpression::anchoredPattern(QStringLiteral("[\\p{L}\\p{N}][\\p{L}\\p{N} ._+&'()-]{0,99}")), QRegularExpression::UseUnicodePropertiesOption);
        return argv.size() == 2 && family.match(argv.at(1)).hasMatch();
    }
    // Updates > Firmware > Check Now: the list of the makers' updates brought up to date (fwupd's own polkit action).
    if (argv.first() == QLatin1String("fwupdmgr"))
        return argv == QStringList{QStringLiteral("fwupdmgr"), QStringLiteral("refresh"), QStringLiteral("--force"), QStringLiteral("--json")};
    // Displays > Night Light: on or off, what Quick Settings' tile runs.
    if (argv.first() == QLatin1String("grassfield-nightshift"))
        return argv.size() == 2 && (argv.at(1) == QLatin1String("on") || argv.at(1) == QLatin1String("off"));
    // General > At the Next Login: this person's own choice file, one of the two sessions.
    if (argv.first() == QLatin1String("/usr/lib/grassfield/grassfield-login"))
        return argv.size() == 3 && argv.at(1) == QLatin1String("set") && (argv.at(2) == QLatin1String("grassfield") || argv.at(2) == QLatin1String("omarchy"));
    // Omarchy's own per-user language switch (it generates the locale through Omarchy's sudoers grant or pkexec): one code.
    if (argv.first() == QLatin1String("omarchy-language"))
        return argv.size() == 2 && isLanguageCode(argv.at(1));
    // Battery > Low Power Mode: Omarchy remembers a power profile for the power adapter and one for the battery, and applies it
    // (power-profiles-daemon, whose own polkit action lets the active session switch).
    if (argv.first() == QLatin1String("omarchy-powerprofiles-set"))
        return argv.size() == 3 && (argv.at(1) == QLatin1String("ac") || argv.at(1) == QLatin1String("battery"))
            && (argv.at(2) == QLatin1String("power-saver") || argv.at(2) == QLatin1String("balanced") || argv.at(2) == QLatin1String("performance"));
    // Displays > Brightness: the same command as the shell's Brightness.qml, one backlight and a whole percentage.
    if (argv.first() == QLatin1String("brightnessctl")) {
        static const QRegularExpression percent(QRegularExpression::anchoredPattern(QStringLiteral("(100|[1-9]?[0-9])%")));
        return argv.size() == 6 && argv.at(1) == QLatin1String("-q") && argv.at(2) == QLatin1String("-d") && isBacklightName(argv.at(3))
            && argv.at(4) == QLatin1String("set") && percent.match(argv.at(5)).hasMatch();
    }
    // Displays > Brightness of an external display (ADR-0045 OC-4): Omarchy's DDC/CI command bounded by coreutils' timeout, one
    // connector and a whole percentage, the form that sets a level (never `+N%` or `N%-`, the brightness keys' steps, which only
    // the shell runs). timeout ends the command's whole process group, its ddcutil included, within 14 s, before the 15 s this
    // action is given (security review, LOW 3). timeout runs nothing else.
    if (argv.first() == QLatin1String("timeout")) {
        static const QRegularExpression percent(QRegularExpression::anchoredPattern(QStringLiteral("(100|[1-9]?[0-9])%")));
        return argv.size() == 7 && argv.at(1) == QLatin1String("-k") && argv.at(2) == QLatin1String("2") && argv.at(3) == QLatin1String("12")
            && argv.at(4) == QLatin1String("omarchy-brightness-display-ddc") && isConnectorName(argv.at(5)) && percent.match(argv.at(6)).hasMatch();
    }
    // Sound: exactly the three forms of the page (qml/System.js): a device made the default, its volume (0.00 to 1.50), its mute.
    if (argv.first() == QLatin1String("wpctl")) {
        static const QRegularExpression id(QRegularExpression::anchoredPattern(QStringLiteral("[0-9]{1,9}")));
        static const QRegularExpression volume(QRegularExpression::anchoredPattern(QStringLiteral("0\\.[0-9]{2}|1\\.[0-4][0-9]|1\\.50")));
        if (argv.size() == 3 && argv.at(1) == QLatin1String("set-default"))
            return id.match(argv.at(2)).hasMatch();
        if (argv.size() == 4 && argv.at(1) == QLatin1String("set-volume"))
            return id.match(argv.at(2)).hasMatch() && volume.match(argv.at(3)).hasMatch();
        if (argv.size() == 4 && argv.at(1) == QLatin1String("set-mute"))
            return id.match(argv.at(2)).hasMatch() && (argv.at(3) == QLatin1String("0") || argv.at(3) == QLatin1String("1"));
        return false;
    }
    // Software Update: set up, switch, repair or turn off Grassfield's updates (the polkit dialog asks for the password).
    if (argv.first() == QLatin1String("/usr/lib/grassfield/grassfield-channel-set"))
        return argv.size() == 2
            && (argv.at(1) == QLatin1String("stable") || argv.at(1) == QLatin1String("beta") || argv.at(1) == QLatin1String("repair")
                || argv.at(1) == QLatin1String("off") || argv.at(1) == QLatin1String("hold") || argv.at(1) == QLatin1String("unhold"));
    // Printers: the user's default printer, or one queue's paper size (~/.cups/lpoptions).
    if (argv.first() == QLatin1String("lpoptions"))
        return (argv.size() == 3 && argv.at(1) == QLatin1String("-d") && isPrinterName(argv.at(2)))
            || (argv.size() == 5 && argv.at(1) == QLatin1String("-p") && isPrinterName(argv.at(2)) && argv.at(3) == QLatin1String("-o")
                && argv.at(4).startsWith(QLatin1String("PageSize=")) && isPaperKeyword(argv.at(4).mid(9)));
    // A printer's sheet: CUPS's test page to one queue, or one waiting document cancelled.
    if (argv.first() == QLatin1String("lp"))
        return argv.size() == 4 && argv.at(1) == QLatin1String("-d") && isPrinterName(argv.at(2)) && argv.at(3) == QLatin1String("/usr/share/cups/data/testprint");
    if (argv.first() == QLatin1String("cancel"))
        return argv.size() == 2 && isPrintJobId(argv.at(1));
    // About > Create Diagnostic Report… (ADR-0053): the installed report, no argument (it writes into the Downloads folder).
    if (argv.first() == QLatin1String("/usr/lib/grassfield/grassfield-report"))
        return argv.size() == 1;
    if (argv.first() != QLatin1String("xdg-open"))
        return true;
    if (argv.size() != 2)
        return false;
    const QString &link = argv.at(1);
    // A network's sign-in page (a captive portal answers any plain http address with it): this one address, the one Arch's
    // NetworkManager asks for its own check, and the shell's (shell/services/Connectivity.qml signInPage).
    if (link == QLatin1String("http://ping.archlinux.org/nm-check.txt"))
        return true;
    if (link.startsWith(QLatin1Char('-')))
        return false;
    for (const QChar c : link) {
        if (c.isSpace() || c.category() == QChar::Other_Control || c.category() == QChar::Other_Format)
            return false;
    }
    const QUrl url(link, QUrl::StrictMode);
    return url.isValid() && url.scheme() == QLatin1String("https") && !url.host().isEmpty() && url.userInfo().isEmpty();
}

} // namespace grassfield::settings
