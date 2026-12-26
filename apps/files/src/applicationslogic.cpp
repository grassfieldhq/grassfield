#include "applicationslogic.h"
#include "../../../ui/i18n/translationloader.h"
#include <QStringDecoder>
#include <QSaveFile>

#include <QCollator>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QHash>
#include <QLocale>
#include <QRegularExpression>
#include <QStandardPaths>
#include <QThread>

#include <algorithm>
#include <memory>

#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>

namespace ApplicationsLogic
{

namespace
{
constexpr qint64 kMaxEntryBytes = 256 * 1024;
constexpr int kMaxDepth = 32; // Quickshell has no limit; loops are cut by the visited set, this only bounds a hostile tree
constexpr int kMaxEntries = 20000;
// Folders walked in one directory tree: a link to /usr under an applications folder took 33 s (every folder is read, and
// each one is canonicalised). Quickshell has no such limit (a documented difference); 5000 covers any real share/applications.
constexpr int kMaxFolders = 5000;

bool hasDesktop(const QString &list, const QStringList &current)
{
    for (const QString &name : list.split(QLatin1Char(';'), Qt::SkipEmptyParts)) {
        if (current.contains(name))
            return true;
    }
    return false;
}

// hidden-entries.sh's terminalHelper(): the Categories value is searched as ";value" for ";TerminalEmulator;" (so a list that
// ends without ';' after it does not count), the Exec value is split on blanks.
bool terminalHelper(const QString &categories, const QString &exec)
{
    if (!(QLatin1Char(';') + categories).contains(QLatin1String(";TerminalEmulator;")))
        return false;
    const QStringList words = exec.split(QRegularExpression(QStringLiteral("[ \t]+")));
    if (words.isEmpty())
        return false;
    QString program = words.first();
    program = program.mid(program.lastIndexOf(QLatin1Char('/')) + 1);
    if (program.endsWith(QLatin1String("client")))
        return true;
    for (int i = 1; i < words.size(); ++i) {
        if (words.at(i) == QLatin1String("--server") || words.at(i) == QLatin1String("--daemon"))
            return true;
    }
    return false;
}

// What Quickshell's DesktopEntries reads. See applicationslogic.h: each line trimmed at both ends (Quickshell 0.3.2), nothing
// around '=', the first [Desktop Entry] group only.
struct Fields {
    QString type, icon, exec, categories, noDisplay, hidden;
    QString name, genericName, comment;
    QHash<QString, QString> names, genericNames, comments; // by locale suffix
    QStringList nameOrder;                                  // the Name[...] suffixes in file order
};

Fields readFields(QByteArray text)
{
    Fields f;
    if (text.startsWith("\xEF\xBB\xBF"))
        text.remove(0, 3);
    bool inEntry = false, seen = false;
    for (const QByteArray &raw : text.split('\n')) {
        const QString line = QString::fromUtf8(raw).trimmed();
        if (line.startsWith(QLatin1Char('['))) {
            inEntry = !seen && line == QLatin1String("[Desktop Entry]");
            seen = seen || inEntry;
            continue;
        }
        if (!inEntry || line.isEmpty() || line.startsWith(QLatin1Char('#')))
            continue;
        const int eq = line.indexOf(QLatin1Char('='));
        if (eq <= 0)
            continue;
        const QString key = line.left(eq);
        const QString value = line.mid(eq + 1);
        auto localized = [&](const QString &base, QString &plain, QHash<QString, QString> &byLocale, QStringList *order) {
            if (key == base) {
                plain = value;
            } else if (key.startsWith(base + QLatin1Char('[')) && key.endsWith(QLatin1Char(']'))) {
                const QString suffix = key.mid(base.size() + 1, key.size() - base.size() - 2);
                if (order && !byLocale.contains(suffix))
                    order->append(suffix);
                byLocale.insert(suffix, value);
            }
        };
        if (key == QLatin1String("Type"))
            f.type = value;
        else if (key == QLatin1String("Icon"))
            f.icon = value;
        else if (key == QLatin1String("Exec"))
            f.exec = value;
        else if (key == QLatin1String("Categories"))
            f.categories = value;
        else if (key == QLatin1String("NoDisplay"))
            f.noDisplay = value;
        else if (key == QLatin1String("Hidden"))
            f.hidden = value;
        else {
            localized(QStringLiteral("Name"), f.name, f.names, &f.nameOrder);
            localized(QStringLiteral("GenericName"), f.genericName, f.genericNames, nullptr);
            localized(QStringLiteral("Comment"), f.comment, f.comments, nullptr);
        }
    }
    return f;
}

// What hidden-entries.sh reads, with its own rules: a trailing blank and CR cut, "Key = value" accepted (but no blank before the
// key), the last of a repeated key wins, every [Desktop Entry] group counts.
struct ScriptFields {
    QString onlyShowIn, notShowIn, categories, exec;
};

ScriptFields readScriptFields(const QByteArray &text)
{
    ScriptFields s;
    static const QRegularExpression only(QStringLiteral("^OnlyShowIn[ \t]*="));
    static const QRegularExpression notIn(QStringLiteral("^NotShowIn[ \t]*="));
    static const QRegularExpression cats(QStringLiteral("^Categories[ \t]*="));
    static const QRegularExpression exec(QStringLiteral("^Exec[ \t]*="));
    static const QRegularExpression afterEquals(QStringLiteral("^[^=]*=[ \t]*"));
    QString group;
    for (const QByteArray &raw : text.split('\n')) {
        QString line = QString::fromUtf8(raw);
        while (line.endsWith(QLatin1Char(' ')) || line.endsWith(QLatin1Char('\t')) || line.endsWith(QLatin1Char('\r')))
            line.chop(1);
        if (line.startsWith(QLatin1Char('['))) {
            group = line;
            continue;
        }
        if (group != QLatin1String("[Desktop Entry]"))
            continue;
        const QString value = QString(line).remove(afterEquals);
        if (only.match(line).hasMatch())
            s.onlyShowIn = value;
        else if (notIn.match(line).hasMatch())
            s.notShowIn = value;
        else if (cats.match(line).hasMatch())
            s.categories = value;
        else if (exec.match(line).hasMatch())
            s.exec = value;
    }
    return s;
}

QString pick(const QString &plain, const QHash<QString, QString> &byLocale, const QStringList &locales)
{
    for (const QString &l : locales) {
        const auto it = byLocale.constFind(l);
        if (it != byLocale.cend() && !it->isEmpty())
            return *it;
    }
    return plain;
}

// The Name the grid shows: Name[fr_FR], Name[fr], Name, else the first Name[...] of the file; empty when there is none.
QString nameOf(const Fields &f, const QStringList &locales)
{
    QString name = pick(f.name, f.names, locales);
    if (name.isEmpty()) {
        for (const QString &suffix : f.nameOrder) {
            if (!f.names.value(suffix).isEmpty())
                return f.names.value(suffix);
        }
    }
    return name;
}

// The text of a desktop file, or a null array: opened without blocking and only when it is a regular file, checked on the
// descriptor itself (a FIFO swapped in after the listing froze the GUI thread). Links are followed, as Quickshell does.
QByteArray readDesktopFile(const QString &path)
{
    const int fd = ::open(QFile::encodeName(path).constData(), O_RDONLY | O_NONBLOCK | O_NOCTTY | O_CLOEXEC);
    if (fd < 0)
        return {};
    struct stat info;
    if (::fstat(fd, &info) != 0 || !S_ISREG(info.st_mode)) {
        ::close(fd);
        return {};
    }
    QByteArray data;
    data.resize(kMaxEntryBytes);
    qsizetype got = 0;
    while (got < data.size()) {
        const ssize_t n = ::read(fd, data.data() + got, size_t(data.size() - got));
        if (n <= 0)
            break;
        got += n;
    }
    ::close(fd);
    data.resize(got);
    return data.isNull() ? QByteArray("") : data;
}

// The ids and paths of every desktop file below `dir` (symlinked folders followed, loops cut), in Quickshell's order: each
// folder's entries sorted by name, case-insensitively, files and folders mixed.
void collect(const QDir &base, const QDir &dir, int depth, QSet<QString> &visited, QList<QPair<QString, QString>> &out, int &folders)
{
    if (depth > kMaxDepth || out.size() >= kMaxEntries || folders >= kMaxFolders)
        return;
    folders++;
    const QString canonical = QFileInfo(dir.absolutePath()).canonicalFilePath();
    if (canonical.isEmpty() || visited.contains(canonical))
        return;
    visited.insert(canonical);
    const QFileInfoList entries =
        dir.entryInfoList(QDir::Files | QDir::Dirs | QDir::NoDotAndDotDot | QDir::Readable, QDir::Name | QDir::IgnoreCase);
    for (const QFileInfo &info : entries) {
        if (info.fileName().contains(QLatin1Char('\n')))
            continue;
        if (info.isDir()) {
            collect(base, QDir(info.absoluteFilePath()), depth + 1, visited, out, folders);
        } else if (info.fileName().endsWith(QLatin1String(".desktop")) && info.isFile()) {
            // isFile(): a regular file (or a link to one); a FIFO, a socket or a device named x.desktop is no entry.
            QString id = base.relativeFilePath(info.absoluteFilePath());
            id.chop(8);
            id.replace(QLatin1Char('/'), QLatin1Char('-'));
            out.append({id, info.absoluteFilePath()});
        }
    }
    visited.remove(canonical);
}

// Model.vendorOf: a reverse-DNS id names its vendor in its second label.
QString vendorOf(const QString &id)
{
    static const QRegularExpression re(QStringLiteral("^[a-z]+\\.([A-Za-z0-9_-]+)\\.[A-Za-z0-9_.-]+$"));
    const QRegularExpressionMatch m = re.match(id);
    if (!m.hasMatch())
        return {};
    static const QHash<QString, QString> known = {{QStringLiteral("gnome"), QStringLiteral("GNOME")}, {QStringLiteral("kde"), QStringLiteral("KDE")},
                                                  {QStringLiteral("xfce"), QStringLiteral("Xfce")}, {QStringLiteral("gimp"), QStringLiteral("GIMP")},
                                                  {QStringLiteral("mozilla"), QStringLiteral("Mozilla")},
                                                  {QStringLiteral("libreoffice"), QStringLiteral("LibreOffice")}};
    const QString v = m.captured(1);
    const auto it = known.constFind(v.toLower());
    return it != known.cend() ? *it : v.left(1).toUpper() + v.mid(1);
}
} // namespace

QStringList defaultHelperIds()
{
    return {QStringLiteral("avahi-discover"), QStringLiteral("bssh"), QStringLiteral("bvnc"), QStringLiteral("lstopo"),
            QStringLiteral("omarchy-browser"),
            QStringLiteral("org.fcitx.Fcitx5"), QStringLiteral("org.fcitx.fcitx5-qt5-gui-wrapper"),
            QStringLiteral("org.fcitx.fcitx5-qt6-gui-wrapper"), QStringLiteral("fcitx5-migrator")};
}

QStringList localeCandidates(const QString &localeName)
{
    QString name = localeName;
    const int dot = name.indexOf(QLatin1Char('.'));
    if (dot >= 0)
        name = name.left(dot);
    const int at = name.indexOf(QLatin1Char('@'));
    if (at >= 0)
        name = name.left(at);
    QStringList out;
    if (name.isEmpty() || name == QLatin1String("C") || name == QLatin1String("POSIX"))
        return out;
    out << name;
    const int underscore = name.indexOf(QLatin1Char('_'));
    if (underscore > 0)
        out << name.left(underscore);
    return out;
}

Environment processEnvironment()
{
    Environment env;
    const QString home = QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation);
    if (!home.isEmpty())
        env.applicationDirs << home + QStringLiteral("/applications");
    for (const QString &dir : QStandardPaths::standardLocations(QStandardPaths::GenericDataLocation)) {
        const QString apps = dir + QStringLiteral("/applications");
        if (!env.applicationDirs.contains(apps))
            env.applicationDirs << apps;
    }
    env.currentDesktop = qEnvironmentVariable("XDG_CURRENT_DESKTOP").split(QLatin1Char(':'), Qt::SkipEmptyParts);
    env.locales = localeCandidates(grassfield::i18n::entryLocale().name());
    const QStringList helpers = defaultHelperIds();
    env.helperIds = QSet<QString>(helpers.cbegin(), helpers.cend());
    return env;
}

bool parseEntry(const QByteArray &text, const QString &id, const QString &path, const Environment &env, Entry *out)
{
    const Fields f = readFields(text);
    if (f.type != QLatin1String("Application"))
        return false;
    // Asked for by a Choose Application panel: listed whatever the grid's display rules say (Environment::alsoListed).
    const bool asked = env.alsoListed.contains(id);
    if ((f.noDisplay == QLatin1String("true") && !asked) || f.hidden == QLatin1String("true"))
        return false;
    const QString name = nameOf(f, env.locales);
    if (name.isEmpty())
        return false;
    if (!asked) {
        const ScriptFields s = readScriptFields(text);
        if (!s.onlyShowIn.isEmpty() && !hasDesktop(s.onlyShowIn, env.currentDesktop))
            return false;
        if (!s.notShowIn.isEmpty() && hasDesktop(s.notShowIn, env.currentDesktop))
            return false;
        if (terminalHelper(s.categories, s.exec))
            return false;
    }
    Entry e;
    e.id = id;
    e.path = path;
    e.name = e.baseName = name;
    e.genericName = pick(f.genericName, f.genericNames, env.locales);
    e.comment = pick(f.comment, f.comments, env.locales);
    e.icon = f.icon;
    e.exec = f.exec;
    e.categories = f.categories.split(QLatin1Char(';'), Qt::SkipEmptyParts);
    *out = e;
    return true;
}

// String.prototype.trim of the grid: the white space of ECMAScript (U+FEFF is one; U+0085 is not) instead of QString::trimmed's.
static QString jsTrim(const QString &text)
{
    auto space = [](QChar c) { return c.unicode() == 0xFEFF || (c.isSpace() && c.unicode() != 0x85); };
    int from = 0;
    int to = int(text.size());
    while (from < to && space(text.at(from)))
        ++from;
    while (to > from && space(text.at(to - 1)))
        --to;
    return text.mid(from, to - from);
}

void disambiguate(QList<Entry> &entries)
{
    QHash<QString, QList<int>> groups;
    for (int i = 0; i < entries.size(); ++i) {
        entries[i].baseName = entries.at(i).name;
        groups[jsTrim(entries.at(i).name).toLower()].append(i);
    }
    for (auto it = groups.cbegin(); it != groups.cend(); ++it) {
        if (it.key().isEmpty() || it.value().size() < 2)
            continue;
        for (const int i : it.value()) {
            Entry &e = entries[i];
            if (e.id.startsWith(QLatin1String("org.grassfield.")))
                continue;
            const QString vendor = vendorOf(e.id);
            const QString generic = jsTrim(e.genericName);
            const QString qualifier = !vendor.isEmpty() ? vendor : (!generic.isEmpty() && generic.toLower() != it.key() ? generic : e.id);
            e.name = e.baseName + QStringLiteral(" (") + qualifier + QLatin1Char(')');
        }
        QHash<QString, int> counts;
        for (const int i : it.value())
            counts[entries.at(i).name]++;
        for (const int i : it.value()) {
            if (counts.value(entries.at(i).name) > 1)
                entries[i].name = entries.at(i).baseName + QStringLiteral(" (") + entries.at(i).id + QLatin1Char(')');
        }
    }
}

QList<Entry> listApplications(const Environment &env)
{
    QSet<QString> seen;
    QList<Entry> result;
    for (const QString &dirPath : env.applicationDirs) {
        const QDir dir(dirPath);
        if (!dir.exists())
            continue;
        QList<QPair<QString, QString>> files;
        QSet<QString> visited;
        int folders = 0;
        collect(dir, dir, 0, visited, files, folders);
        // A file that is not an application with a Name (a Link, a Directory, no Name) does not exist for Quickshell: it masks
        // nothing. A valid one does, also when it is then not listed (Hidden=true, NoDisplay=true, OnlyShowIn elsewhere), and
        // of two valid files of one id in this directory the later one in the sorted walk wins.
        struct Candidate {
            QString path;
            QByteArray text;
        };
        QHash<QString, Candidate> winner;
        QStringList order;
        for (const auto &file : std::as_const(files)) {
            if (seen.contains(file.first))
                continue;
            const QByteArray text = readDesktopFile(file.second);
            if (text.isNull())
                continue;
            const Fields fields = readFields(text);
            if (fields.type != QLatin1String("Application") || nameOf(fields, env.locales).isEmpty())
                continue;
            if (!winner.contains(file.first))
                order << file.first;
            winner.insert(file.first, {file.second, text});
        }
        for (const QString &id : std::as_const(order)) {
            // The highest-priority directory that has an id counts.
            seen.insert(id);
            if (env.helperIds.contains(id) && !env.alsoListed.contains(id))
                continue;
            Entry entry;
            if (parseEntry(winner.value(id).text, id, winner.value(id).path, env, &entry))
                result.append(entry);
        }
    }
    disambiguate(result);
    QCollator collator;
    collator.setCaseSensitivity(Qt::CaseInsensitive);
    collator.setNumericMode(true);
    std::sort(result.begin(), result.end(), [&collator](const Entry &a, const Entry &b) {
        const int c = collator.compare(a.name, b.name);
        return c != 0 ? c < 0 : a.id < b.id;
    });
    return result;
}

QStringList execArguments(const QString &exec)
{
    QStringList raw;
    QString current;
    bool inArg = false;
    bool quoted = false;
    for (qsizetype i = 0; i < exec.size(); i++) {
        const QChar c = exec.at(i);
        if (quoted) {
            if (c == QLatin1Char('\\') && i + 1 < exec.size() && QStringLiteral("\"$`\\").contains(exec.at(i + 1))) {
                current += exec.at(++i);
            } else if (c == QLatin1Char('"')) {
                quoted = false;
            } else {
                current += c;
            }
        } else if (c == QLatin1Char('"')) {
            quoted = true;
            inArg = true;
        } else if (c == QLatin1Char(' ') || c == QLatin1Char('\t')) {
            if (inArg)
                raw << current;
            current.clear();
            inArg = false;
        } else {
            current += c;
            inArg = true;
        }
    }
    if (inArg)
        raw << current;
    static const QRegularExpression whole(QStringLiteral("^%[a-zA-Z]$"));
    static const QRegularExpression code(QStringLiteral("%(.)"));
    QStringList out;
    for (const QString &arg : std::as_const(raw)) {
        if (whole.match(arg).hasMatch())
            continue;
        QString a = arg;
        QString cleaned;
        qsizetype last = 0;
        QRegularExpressionMatchIterator it = code.globalMatch(a);
        while (it.hasNext()) {
            const QRegularExpressionMatch m = it.next();
            cleaned += a.mid(last, m.capturedStart() - last);
            if (m.captured(1) == QLatin1String("%"))
                cleaned += QLatin1Char('%');
            last = m.capturedEnd();
        }
        cleaned += a.mid(last);
        out << cleaned;
    }
    return out;
}

QStringList launchCommand(const QString &exec, bool runInTerminal)
{
    QStringList command = execArguments(exec);
    if (command.isEmpty())
        return {};
    if (runInTerminal)
        command.prepend(QStringLiteral("xdg-terminal-exec"));
    return command;
}

QStringList terminalAtFolder(const QString &folder)
{
    QStringList command{QStringLiteral("xdg-terminal-exec")};
    // xdg-terminal-exec 0.14 reads its --dir value with `IFS='=' read`, which drops a trailing '=' and stops at a line break: a
    // folder ending in '=' gets a '/' after it (the same folder), and one with a line break gets no --dir (the working
    // directory, which a terminal that runs as one instance for all its windows does not follow).
    if (folder.startsWith(QLatin1Char('/')) && !folder.contains(QLatin1Char('\n')) && !folder.contains(QLatin1Char('\r'))) {
        const QString dir = folder.endsWith(QLatin1Char('=')) ? folder + QLatin1Char('/') : folder;
        command << QStringLiteral("--dir=") + dir;
    }
    return command;
}

namespace
{
// Only touched on the GUI thread.
QList<QThread *> g_listings;
void forgetListing(QThread *thread)
{
    g_listings.removeAll(thread);
}
} // namespace

void startListing(const Environment &env, ListingDone done)
{
    auto result = std::make_shared<QList<Entry>>();
    QThread *thread = QThread::create([env, result] { *result = listApplications(env); });
    g_listings.append(thread);
    // finished() comes from the worker; the thread object lives here, so the handler runs on the GUI thread.
    QObject::connect(thread, &QThread::finished, thread, [thread, result, done] {
        if (!g_listings.contains(thread))
            return; // waited for at quit (the queued call was already posted): nobody wants the answer, the waiter deletes it
        forgetListing(thread);
        thread->deleteLater();
        if (done)
            done(*result);
    });
    thread->start();
}

bool waitForListings(int ms)
{
    QElapsedTimer clock;
    clock.start();
    const QList<QThread *> running = g_listings;
    bool all = true;
    for (QThread *thread : running) {
        const qint64 left = qMax<qint64>(0, ms - clock.elapsed());
        if (thread->wait(left)) {
            forgetListing(thread); // finished and waited for: no answer is wanted
            thread->deleteLater();
        } else {
            all = false;
        }
    }
    return all;
}

int runningListings()
{
    return int(g_listings.size());
}

QStringList iconRoots()
{
    QStringList candidates = {qEnvironmentVariable("HOME"), QStandardPaths::writableLocation(QStandardPaths::GenericDataLocation)};
    candidates << QStandardPaths::standardLocations(QStandardPaths::GenericDataLocation);
    candidates << QStringLiteral("/usr") << QStringLiteral("/opt") << QStringLiteral("/var/lib/flatpak") << QStringLiteral("/var/lib/snapd/desktop")
               << QStringLiteral("/var/lib/AccountsService/icons") << QStringLiteral("/tmp") << QStringLiteral("/var/tmp")
               << qEnvironmentVariable("XDG_RUNTIME_DIR") << QStringLiteral("/media") << QStringLiteral("/mnt") << QStringLiteral("/run/media")
               << QStringLiteral("/srv");
    QStringList roots;
    for (const QString &c : std::as_const(candidates)) {
        if (!c.startsWith(QLatin1Char('/')))
            continue;
        const QString real = QFileInfo(c).canonicalFilePath();
        if (!real.isEmpty() && real != QLatin1String("/") && !roots.contains(real))
            roots << real;
    }
    return roots;
}

// Opens an Icon= file by the shell's rules (see safeIconFile): the descriptor, or -1. *realPath gets the real path.
static int openIconFile(const QString &path, const QStringList &roots, qint64 cap, QString *realPath)
{
    auto under = [&roots](const QString &p) {
        for (const QString &r : roots) {
            if (p == r || p.startsWith(r + QLatin1Char('/')))
                return true;
        }
        return false;
    };
    static const QRegularExpression control(QStringLiteral("[\\x00-\\x1f\\x7f]"));
    if (!path.startsWith(QLatin1Char('/')) || path.size() > 4096 || path.contains(control))
        return -1;
    const QString real = QFileInfo(path).canonicalFilePath();
    if (real.isEmpty() || !under(real))
        return -1;
    const QByteArray native = QFile::encodeName(real);
    struct stat info;
    if (::lstat(native.constData(), &info) != 0 || !S_ISREG(info.st_mode))
        return -1;
    const int fd = ::open(native.constData(), O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_NOCTTY | O_CLOEXEC);
    if (fd < 0)
        return -1;
    bool ok = ::fstat(fd, &info) == 0 && S_ISREG(info.st_mode) && info.st_size > 0 && info.st_size <= cap;
    if (ok) {
        char link[4097];
        const QByteArray self = "/proc/self/fd/" + QByteArray::number(fd);
        const ssize_t n = ::readlink(self.constData(), link, sizeof(link) - 1);
        ok = n > 0 && under(QString::fromLocal8Bit(link, static_cast<int>(n)));
    }
    if (!ok) {
        ::close(fd);
        return -1;
    }
    if (realPath)
        *realPath = real;
    return fd;
}

QString safeIconFile(const QString &path, const QStringList &roots, qint64 cap)
{
    QString real;
    const int fd = openIconFile(path, roots, cap, &real);
    if (fd < 0)
        return {};
    ::close(fd);
    return real;
}

QByteArray readIconFile(const QString &path, const QStringList &roots, qint64 cap)
{
    const int fd = openIconFile(path, roots, cap, nullptr);
    if (fd < 0)
        return {};
    // The size was checked on this descriptor; read at most that much (the file may be growing).
    struct stat info;
    QByteArray data;
    if (::fstat(fd, &info) == 0 && info.st_size > 0 && info.st_size <= cap) {
        data.resize(qsizetype(info.st_size));
        qsizetype got = 0;
        while (got < data.size()) {
            const ssize_t n = ::read(fd, data.data() + got, size_t(data.size() - got));
            if (n <= 0)
                break;
            got += n;
        }
        data.resize(got);
    }
    ::close(fd);
    return data;
}

QUrl locationUrl()
{
    return QUrl(QStringLiteral("grassfield-apps:/"));
}

bool isLocationUrl(const QUrl &url)
{
    return url.scheme() == QLatin1String("grassfield-apps");
}

QUrl entryUrl(const QString &id)
{
    QUrl url;
    url.setScheme(QStringLiteral("grassfield-app"));
    url.setPath(QLatin1Char('/') + id);
    return url;
}

QString entryId(const QUrl &url)
{
    if (url.scheme() != QLatin1String("grassfield-app"))
        return {};
    return url.path().mid(1);
}

} // namespace ApplicationsLogic

namespace DefaultApps
{
namespace
{
const QString kGroup = QStringLiteral("[Default Applications]");

bool isGroupLine(const QString &line)
{
    const QString t = line.trimmed();
    return t.startsWith(QLatin1Char('[')) && t.endsWith(QLatin1Char(']'));
}

// The key of an entry line ("image/png=a.desktop;" -> "image/png"), "" for a comment, a blank or a group line.
QString keyOf(const QString &line)
{
    const QString t = line.trimmed();
    if (t.isEmpty() || t.startsWith(QLatin1Char('#')) || isGroupLine(t))
        return {};
    const int eq = t.indexOf(QLatin1Char('='));
    return eq > 0 ? t.left(eq).trimmed() : QString();
}

QString valueOf(const QString &line)
{
    const int eq = line.indexOf(QLatin1Char('='));
    return eq < 0 ? QString() : line.mid(eq + 1).trimmed();
}

// A MIME type as written in a list: "type/subtype", printable ASCII, no '=' or ';'.
bool validType(const QString &type)
{
    static const QRegularExpression re(QStringLiteral("^[A-Za-z0-9!#$&^_.+-]+/[A-Za-z0-9!#$&^_.+-]+$"));
    return re.match(type).hasMatch();
}

// A desktop id: a file name ending in .desktop, no path, no '=' or ';'.
bool validId(const QString &id)
{
    static const QRegularExpression re(QStringLiteral("^[A-Za-z0-9_.-]+\\.desktop$"));
    return re.match(id).hasMatch();
}
} // namespace

bool grassfieldDesktop(const QString &currentDesktop)
{
    for (const QString &name : currentDesktop.split(QLatin1Char(':'), Qt::SkipEmptyParts)) {
        if (name.trimmed().compare(QLatin1String("Grassfield"), Qt::CaseInsensitive) == 0)
            return true;
    }
    return false;
}

QHash<QString, QString> defaults(const QString &listText)
{
    QHash<QString, QString> out;
    bool in = false;
    for (const QString &line : listText.split(QLatin1Char('\n'))) {
        if (isGroupLine(line)) {
            in = line.trimmed() == kGroup;
            continue;
        }
        const QString key = in ? keyOf(line) : QString();
        if (key.isEmpty() || out.contains(key))
            continue;
        const QString first = valueOf(line).split(QLatin1Char(';'), Qt::SkipEmptyParts).value(0).trimmed();
        if (!first.isEmpty())
            out.insert(key, first);
    }
    return out;
}

QString withDefault(const QString &listText, const QString &type, const QString &desktopId)
{
    if (!validType(type) || !validId(desktopId))
        return listText;
    QStringList lines = listText.isEmpty() ? QStringList() : listText.split(QLatin1Char('\n'));
    if (!lines.isEmpty() && lines.last().isEmpty())
        lines.removeLast();
    const QString entry = type + QLatin1Char('=') + desktopId + QLatin1Char(';');
    int group = -1;
    int end = int(lines.size());
    for (int i = 0; i < lines.size(); ++i) {
        if (!isGroupLine(lines.at(i)))
            continue;
        if (group >= 0) {
            end = i;
            break;
        }
        if (lines.at(i).trimmed() == kGroup)
            group = i;
    }
    if (group < 0) {
        if (!lines.isEmpty() && !lines.last().trimmed().isEmpty())
            lines << QString();
        lines << kGroup << entry;
        return lines.join(QLatin1Char('\n')) + QLatin1Char('\n');
    }
    for (int i = group + 1; i < end; ++i) {
        if (keyOf(lines.at(i)) == type) {
            lines[i] = entry;
            // A repeated key of the same group goes: the first one counts.
            for (int k = end - 1; k > i; --k) {
                if (keyOf(lines.at(k)) == type)
                    lines.removeAt(k);
            }
            return lines.join(QLatin1Char('\n')) + QLatin1Char('\n');
        }
    }
    // After the group's last entry (blank lines before the next group stay there).
    int at = end;
    while (at > group + 1 && lines.at(at - 1).trimmed().isEmpty())
        --at;
    lines.insert(at, entry);
    return lines.join(QLatin1Char('\n')) + QLatin1Char('\n');
}

QString withSeeds(const QString &listText, const QList<QPair<QString, QString>> &seeds)
{
    const QHash<QString, QString> have = defaults(listText);
    QString text = listText;
    for (const auto &seed : seeds) {
        if (!have.contains(seed.first) && !defaults(text).contains(seed.first))
            text = withDefault(text, seed.first, seed.second);
    }
    return text;
}

QStringList desktopMimeTypes(const QString &desktopText)
{
    bool in = false;
    for (const QString &line : desktopText.split(QLatin1Char('\n'))) {
        if (isGroupLine(line)) {
            if (in)
                break;
            in = line.trimmed() == QLatin1String("[Desktop Entry]");
            continue;
        }
        if (in && keyOf(line) == QLatin1String("MimeType"))
            return valueOf(line).split(QLatin1Char(';'), Qt::SkipEmptyParts);
    }
    return {};
}

QStringList seededTypes(const QString &desktopId, const QStringList &mimeTypes)
{
    QStringList out;
    for (const QString &raw : mimeTypes) {
        const QString type = raw.trimmed();
        if (!validType(type))
            continue;
        const bool take = desktopId == QLatin1String("org.grassfield.Preview.desktop") ? type.startsWith(QLatin1String("image/")) || type == QLatin1String("application/pdf")
                          : desktopId == QLatin1String("org.grassfield.Files.desktop") ? type == QLatin1String("inode/directory")
                                                                                       : false;
        if (take && !out.contains(type))
            out << type;
    }
    return out;
}

QHash<QString, QString> mergedDefaults(const QStringList &listTexts)
{
    QHash<QString, QString> out;
    for (const QString &text : listTexts) {
        const QHash<QString, QString> one = defaults(text);
        for (auto it = one.cbegin(); it != one.cend(); ++it) {
            if (!out.contains(it.key()))
                out.insert(it.key(), it.value());
        }
    }
    return out;
}

QList<QPair<QString, QString>> seedsAllowed(const QList<QPair<QString, QString>> &seeds, const QHash<QString, QString> &userDefaults,
                                            const QHash<QString, QString> &stockDefaults)
{
    QList<QPair<QString, QString>> out;
    for (const auto &seed : seeds) {
        const auto mine = userDefaults.constFind(seed.first);
        if (mine == userDefaults.constEnd() || (stockDefaults.contains(seed.first) && stockDefaults.value(seed.first) == mine.value()))
            out.append(seed);
    }
    return out;
}

bool readListFile(const QString &path, bool refuseLink, QString *text)
{
    text->clear();
    const QFileInfo info(path);
    if (!info.exists() && !info.isSymLink())
        return true;
    if (!info.isFile() || (refuseLink && info.isSymLink()) || info.size() > 1024 * 1024)
        return false;
    QFile file(path);
    if (!file.open(QIODevice::ReadOnly))
        return false;
    const QByteArray bytes = file.read(1024 * 1024 + 1);
    if (bytes.size() > 1024 * 1024)
        return false;
    QStringDecoder utf8(QStringDecoder::Utf8);
    const QString decoded = utf8(bytes);
    if (utf8.hasError())
        return false;
    *text = decoded;
    return true;
}

QStringList lookupLists(const QStringList &configLocations, const QStringList &dataLocations, const QStringList &desktops)
{
    QStringList out;
    const QString own = configLocations.isEmpty() ? QString() : configLocations.first() + QLatin1Char('/') + QLatin1String(kListName);
    const auto add = [&](const QString &dir) {
        if (dir.isEmpty() || !QDir::isAbsolutePath(dir))
            return;
        for (const QString &desktop : desktops) {
            const QString name = desktop.trimmed().toLower();
            if (name.isEmpty() || name.contains(QLatin1Char('/')))
                continue;
            const QString path = dir + QLatin1Char('/') + name + QStringLiteral("-mimeapps.list");
            if (path != own && !out.contains(path))
                out << path;
        }
        const QString path = dir + QStringLiteral("/mimeapps.list");
        if (!out.contains(path))
            out << path;
    };
    for (const QString &dir : configLocations)
        add(dir);
    for (const QString &dir : dataLocations)
        add(dir.isEmpty() ? QString() : dir + QStringLiteral("/applications"));
    return out;
}

bool seedSessionDefaults(const QString &configDir, const QStringList &applicationDirs, const QString &omarchyDir, const QStringList &userLists)
{
    if (configDir.isEmpty() || !QDir::isAbsolutePath(configDir))
        return false;
    QList<QPair<QString, QString>> seeds;
    for (const QString &id : {QStringLiteral("org.grassfield.Files.desktop"), QStringLiteral("org.grassfield.Preview.desktop")}) {
        for (const QString &dir : applicationDirs) {
            QFile file(dir + QLatin1Char('/') + id);
            // A regular file of a sane size only (never a FIFO or a device).
            const QFileInfo info(file);
            if (!info.isFile() || info.size() > 256 * 1024)
                continue;
            if (!file.open(QIODevice::ReadOnly))
                continue;
            for (const QString &type : seededTypes(id, desktopMimeTypes(QString::fromUtf8(file.readAll()))))
                seeds.append({type, id});
            break; // the first file of an id is the one the lookup uses
        }
    }
    // A default in any list the lookup reads after the session's own (the user's, the system's, the deprecated data ones) keeps
    // its application unless it is Omarchy's stock one (seedsAllowed). A list that cannot be read counts as one that names
    // nothing (Omarchy's) or as a choice for every type (one of `userLists`: nothing is seeded then).
    QStringList user;
    for (const QString &path : userLists) {
        QString text;
        if (!readListFile(path, false, &text))
            return false;
        user << text;
    }
    QStringList stock;
    if (!omarchyDir.isEmpty()) {
        for (const char *rel : {"config/hyprland-mimeapps.list", "default/applications/mimeapps.list"}) {
            QString text;
            if (readListFile(omarchyDir + QLatin1Char('/') + QLatin1String(rel), false, &text))
                stock << text;
        }
    }
    seeds = seedsAllowed(seeds, mergedDefaults(user), mergedDefaults(stock));
    if (seeds.isEmpty())
        return false;
    const QString path = configDir + QLatin1Char('/') + QLatin1String(kListName);
    // The session's own file: a regular file of a sane size in UTF-8, never through a link (readListFile).
    QString text;
    if (!readListFile(path, true, &text))
        return false;
    const QString next = withSeeds(text, seeds);
    if (next == text)
        return false;
    if (!QDir().mkpath(configDir))
        return false;
    QSaveFile out(path);
    if (!out.open(QIODevice::WriteOnly))
        return false;
    out.write(next.toUtf8());
    return out.commit();
}
} // namespace DefaultApps

// ---- Bundled apps (ADR-0055 D-6): Sanaga for the web, Notes for Markdown ------------------------------------------------------
namespace DefaultApps
{
namespace
{
// Omarchy's routing entry: it runs omarchy-launch-browser, which reads the default browser again.
const QString kRouting = QStringLiteral("omarchy-browser.desktop");

// The texts of the lists, or false when one cannot be read as a list (nothing is decided then).
bool readLists(const QStringList &paths, QStringList *texts)
{
    for (const QString &path : paths) {
        QString text;
        if (!readListFile(path, false, &text))
            return false;
        texts->append(text);
    }
    return true;
}

// The desktop id the lookup gives `type` in the lists, in their order, leaving out the routing entry (as Omarchy's
// omarchy-cmd-default-browser does); "" when none names one.
QString lookedUp(const QStringList &texts, const QString &type)
{
    for (const QString &text : texts) {
        const QString id = defaults(text).value(type);
        if (!id.isEmpty() && id != kRouting)
            return id;
    }
    return {};
}

// The words of an Exec= line as the desktop entry specification quotes them: double quotes with backslash escapes, and the
// single quotes a careless writer uses.
QStringList execWords(const QString &exec)
{
    QStringList words;
    QString cur;
    bool have = false;
    QChar quote;
    for (int i = 0; i < exec.size(); ++i) {
        const QChar c = exec.at(i);
        if (!quote.isNull()) {
            if (c == quote)
                quote = QChar();
            else if (c == QLatin1Char('\\') && quote == QLatin1Char('"') && i + 1 < exec.size())
                cur += exec.at(++i);
            else
                cur += c;
        } else if (c == QLatin1Char('"') || c == QLatin1Char('\'')) {
            quote = c;
            have = true;
        } else if (c.isSpace()) {
            if (have)
                words << cur;
            cur.clear();
            have = false;
        } else {
            if (c == QLatin1Char('\\') && i + 1 < exec.size())
                cur += exec.at(++i);
            else
                cur += c;
            have = true;
        }
    }
    if (have)
        words << cur;
    return words;
}

// The program a word list starts, "" for a launcher that resolves the default again (or for nothing usable). uwsm-app and `uwsm app`
// only start the program they are given: that one is the answer.
QString startedProgram(const QStringList &words, int depth)
{
    if (words.isEmpty() || depth > 3)
        return {};
    const QString program = words.first().section(QLatin1Char('/'), -1);
    QStringList rest;
    if (program == QLatin1String("uwsm-app"))
        rest = words.mid(1);
    else if (program == QLatin1String("uwsm") && words.value(1) == QLatin1String("app"))
        rest = words.mid(2);
    else {
        static const QStringList launchers = {QStringLiteral("gio"),     QStringLiteral("gtk-launch"), QStringLiteral("sh"),    QStringLiteral("bash"),
                                              QStringLiteral("dash"),    QStringLiteral("zsh"),        QStringLiteral("fish"),  QStringLiteral("env"),
                                              QStringLiteral("uwsm"),    QStringLiteral("systemd-run"), QStringLiteral("kde-open"), QStringLiteral("gnome-open"),
                                              QStringLiteral("exo-open"), QStringLiteral("sensible-browser"), QStringLiteral("x-www-browser")};
        const bool launcher = program.isEmpty() || program.startsWith(QLatin1String("omarchy-")) || program.startsWith(QLatin1String("xdg-")) || launchers.contains(program);
        return launcher ? QString() : words.first();
    }
    const qsizetype dashes = rest.indexOf(QStringLiteral("--"));
    if (dashes >= 0)
        return startedProgram(rest.mid(dashes + 1), depth + 1);
    for (qsizetype i = 0; i < rest.size(); ++i) {
        if (!rest.at(i).startsWith(QLatin1Char('-')))
            return startedProgram(rest.mid(i), depth + 1);
    }
    return {};
}

bool launcherWords(const QStringList &words, int depth)
{
    return startedProgram(words, depth).isEmpty();
}

// Whether a program exists as GLib resolves it: an absolute path to an executable regular file, or a name found in $PATH.
bool programRuns(const QString &program)
{
    if (program.isEmpty() || program.contains(QChar(0)))
        return false;
    if (program.startsWith(QLatin1Char('/'))) {
        const QFileInfo info(program);
        return info.isFile() && info.isExecutable();
    }
    return program.contains(QLatin1Char('/')) ? false : !QStandardPaths::findExecutable(program).isEmpty();
}

struct EntryFields {
    QString exec;
    QString tryExec;
    bool duplicate = false; // Exec, TryExec or Type twice in [Desktop Entry], or the group twice (GLib merges them and keeps the last): refused
};

// The first Exec= of a desktop file's [Desktop Entry] group.
EntryFields entryFields(const QString &desktopText)
{
    EntryFields out;
    bool in = false;
    int execs = 0, tryExecs = 0, types = 0, groups = 0;
    for (const QString &line : desktopText.split(QLatin1Char('\n'))) {
        if (isGroupLine(line)) {
            in = line.trimmed() == QLatin1String("[Desktop Entry]");
            if (in)
                ++groups; // the whole file is read: a second [Desktop Entry] group is merged by GLib, its Exec would win
            continue;
        }
        if (!in)
            continue;
        const QString key = keyOf(line);
        if (key == QLatin1String("Exec") && execs++ == 0)
            out.exec = valueOf(line);
        else if (key == QLatin1String("TryExec") && tryExecs++ == 0)
            out.tryExec = valueOf(line);
        else if (key == QLatin1String("Type"))
            ++types;
    }
    out.duplicate = execs > 1 || tryExecs > 1 || types > 1 || groups > 1;
    return out;
}

// Whether the first file of `id` in `dirs` is a regular entry that handles at least one of `types` and whose Exec is no
// launcher: a ~/.local copy that runs xdg-open would loop, so it is never a target (the fork storm of 2026-10-30).
bool usableEntry(const QStringList &dirs, const QString &id, const QStringList &types)
{
    // No check of ".." here: the seed's ids are fixed (sanaga.desktop, grassfield-notes.desktop). Where an id comes from outside (the
    // stand-in, the Settings list) a ".." is refused, as "-" of an id is also read as a folder.
    for (const QString &dir : dirs) {
        const QFileInfo info(dir + QLatin1Char('/') + id);
        if (!info.isFile() || info.size() > 256 * 1024)
            continue;
        QFile file(info.filePath());
        if (!file.open(QIODevice::ReadOnly))
            continue;
        const QString text = QString::fromUtf8(file.readAll());
        const EntryFields fields = entryFields(text);
        if (fields.duplicate)
            return false; // which Exec runs depends on the reader: refused
        if (isLauncherExec(fields.exec))
            return false;
        // A program that is not there (a removed package, a typo) is never seeded: gio would have no default browser then.
        if (!programRuns(startedProgram(execWords(fields.exec), 0)) || (!fields.tryExec.isEmpty() && !programRuns(fields.tryExec)))
            return false;
        const QStringList have = desktopMimeTypes(text);
        for (const QString &t : types) {
            if (have.contains(t))
                return true;
        }
        return false;
    }
    return false;
}

bool writeWhole(const QString &path, const QString &text)
{
    if (!QDir().mkpath(QFileInfo(path).absolutePath()))
        return false;
    QSaveFile out(path);
    if (!out.open(QIODevice::WriteOnly))
        return false;
    out.write(text.toUtf8());
    return out.commit();
}
} // namespace

QList<BundledGroup> bundledGroups()
{
    return {{QStringLiteral("web"),
             QStringLiteral("sanaga.desktop"),
             {QStringLiteral("x-scheme-handler/http"), QStringLiteral("x-scheme-handler/https"), QStringLiteral("text/html"), QStringLiteral("application/xhtml+xml")}},
            {QStringLiteral("notes"), QStringLiteral("grassfield-notes.desktop"), {QStringLiteral("text/markdown"), QStringLiteral("text/x-markdown")}}};
}

bool isLauncherExec(const QString &exec)
{
    return launcherWords(execWords(exec), 0);
}

QString withoutDefaults(const QString &listText, const QStringList &types, const QString &desktopId)
{
    QStringList out;
    bool in = false;
    for (const QString &line : listText.split(QLatin1Char('\n'))) {
        if (isGroupLine(line)) {
            in = line.trimmed() == kGroup;
            out << line;
            continue;
        }
        const QString key = in ? keyOf(line) : QString();
        if (!key.isEmpty() && types.contains(key) && (desktopId.isEmpty() || valueOf(line).split(QLatin1Char(';'), Qt::SkipEmptyParts).value(0).trimmed() == desktopId))
            continue;
        out << line;
    }
    return out.join(QLatin1Char('\n'));
}

bool parseState(const QString &text, QHash<QString, QString> *out)
{
    out->clear();
    for (const QString &raw : text.split(QLatin1Char('\n'))) {
        const QString line = raw.trimmed();
        if (line.isEmpty() || line.startsWith(QLatin1Char('#')))
            continue;
        const int eq = int(line.indexOf(QLatin1Char('=')));
        if (eq <= 0)
            return false;
        out->insert(line.left(eq), line.mid(eq + 1));
    }
    return true;
}

bool seedBundledApps(const QString &configDir, const QString &stateFile, const QStringList &applicationDirs, const QString &omarchyDir, const QStringList &userLists)
{
    if (configDir.isEmpty() || !QDir::isAbsolutePath(configDir) || stateFile.isEmpty() || !QDir::isAbsolutePath(stateFile))
        return false;
    // Every list the lookup reads decides a first seed; only the user's own (the configuration directory's: mimeapps.list and the
    // desktop lists there) are watched afterwards, so a package update of /usr/share/applications/mimeapps.list never counts.
    // Grassfield never writes, edits or deletes a line of the user's own lists: it only reads them.
    QStringList user;
    if (!readLists(userLists, &user))
        return false; // a list that cannot be read: nothing is decided
    const QString ownPrefix = configDir + QLatin1Char('/');
    QStringList own;
    for (qsizetype i = 0; i < userLists.size(); ++i) {
        if (userLists.at(i).startsWith(ownPrefix))
            own << user.at(i);
    }
    QStringList stock;
    if (!omarchyDir.isEmpty()) {
        for (const char *rel : {"config/hyprland-mimeapps.list", "default/applications/mimeapps.list"}) {
            QString text;
            if (readListFile(omarchyDir + QLatin1Char('/') + QLatin1String(rel), false, &text) && !text.isEmpty())
                stock << text;
        }
    }
    // What Omarchy itself names for the web: a browser it set up, not one the person picked.
    QStringList stockWeb = {kRouting};
    for (const QString &text : std::as_const(stock)) {
        for (const QString &type : {QStringLiteral("x-scheme-handler/http"), QStringLiteral("x-scheme-handler/https")}) {
            const QString id = defaults(text).value(type);
            if (!id.isEmpty() && !stockWeb.contains(id))
                stockWeb << id;
        }
    }
    QString stateText;
    QHash<QString, QString> state;
    if (!readListFile(stateFile, true, &stateText) || !parseState(stateText, &state))
        return false; // an unreadable or corrupt record: the person's choice is left alone
    const QString listPath = configDir + QLatin1Char('/') + QLatin1String(kListName);
    QString list;
    if (!readListFile(listPath, true, &list))
        return false;
    // The session list in two stages. Removals (a group the person took over) are written BEFORE the record, so that a failed write
    // never leaves our entries behind for a group that is no more ours (the next start finds the same difference and redoes it);
    // additions (a first seed, entries put back) AFTER it, so that a failed write never leaves entries that read as the person's own.
    const QString listOriginal = list;
    QString removed = list;
    bool changedState = false;
    const auto seedsOf = [](const BundledGroup &g) {
        QList<QPair<QString, QString>> seeds;
        for (const QString &t : g.types)
            seeds.append({t, g.desktopId});
        return seeds;
    };
    for (const BundledGroup &g : bundledGroups()) {
        const QString key = g.name + QStringLiteral(".state");
        const QString st = state.value(key);
        if (st == QLatin1String("done"))
            continue;
        if (!st.isEmpty() && st != QLatin1String("seeded") && st != QLatin1String("user"))
            continue; // a value this version does not know: left alone
        const auto valueKey = [&](const QString &t) { return g.name + QLatin1Char('.') + t; };
        const auto nowOwn = [&](const QString &t) { return lookedUp(own, t); };
        // The group is the person's from now on: our entries leave the session list (theirs stay), never to come back.
        const auto takeOver = [&](const QString &application) {
            removed = withoutDefaults(removed, g.types, application);
            list = withoutDefaults(list, g.types, application);
            state.insert(key, QStringLiteral("done"));
            changedState = true;
        };
        if (st.isEmpty()) {
            if (!usableEntry(applicationDirs, g.desktopId, g.types))
                continue; // not installed (yet), or a launcher: nothing is recorded, a later start tries again
            // First time. A choice anywhere keeps the whole group out, for good. The session list's own entries for this app are
            // ours, not a choice.
            const QHash<QString, QString> session = defaults(list);
            bool choice = false;
            for (const QString &t : g.types) {
                if (session.contains(t) && session.value(t) != g.desktopId) {
                    choice = true;
                    break;
                }
                const QString value = lookedUp(user, t);
                if (value.isEmpty())
                    continue;
                bool isStock = g.name == QLatin1String("web") && stockWeb.contains(value);
                for (const QString &s : std::as_const(stock)) {
                    if (defaults(s).value(t) == value)
                        isStock = true;
                }
                if (!isStock)
                    choice = true;
            }
            if (choice) {
                state.insert(key, QStringLiteral("done"));
                changedState = true;
                continue;
            }
            list = withSeeds(list, seedsOf(g));
            state.insert(key, QStringLiteral("seeded"));
            for (const QString &t : g.types)
                state.insert(valueKey(t), nowOwn(t).isEmpty() ? QStringLiteral("-") : nowOwn(t));
            changedState = true;
            continue;
        }
        // seeded or user: all the baseline values must be there, else this record is not ours to judge.
        bool haveBaseline = true;
        for (const QString &t : g.types)
            haveBaseline = haveBaseline && state.contains(valueKey(t));
        if (!haveBaseline)
            continue;
        const auto recorded = [&](const QString &t) {
            const QString v = state.value(valueKey(t));
            return v == QLatin1String("-") ? QString() : v;
        };
        const QHash<QString, QString> session = defaults(list);
        if (st == QLatin1String("seeded")) {
            // An entry of the session list that is no more ours (Change All… in Files, a hand edit) is the person's choice: a user
            // choice, so the seed yields (a choice made by hand always wins); the entry they made stays.
            bool elsewhere = false;
            for (const QString &t : g.types)
                elsewhere = elsewhere || (session.contains(t) && session.value(t) != g.desktopId);
            if (elsewhere) {
                takeOver(g.desktopId);
                continue;
            }
        }
        bool same = true;
        for (const QString &t : g.types)
            same = same && recorded(t) == nowOwn(t);
        if (same) {
            if (st == QLatin1String("seeded"))
                list = withSeeds(list, seedsOf(g)); // entries missing (a first write that failed) are put back, never replaced
            continue;
        }
        if (st == QLatin1String("user")) {
            // Settings or the xdg-settings stand-in wrote the choice and the baseline; the lists agreeing with it only move the baseline.
            const QString chosen = state.value(g.name + QStringLiteral(".chosen"));
            bool agrees = !chosen.isEmpty();
            for (const QString &t : g.types)
                agrees = agrees && (nowOwn(t).isEmpty() || nowOwn(t) == chosen);
            if (agrees) {
                for (const QString &t : g.types)
                    state.insert(valueKey(t), nowOwn(t).isEmpty() ? QStringLiteral("-") : nowOwn(t));
                changedState = true;
                continue;
            }
            // Something else wrote the user's lists after the choice (xdg-settings outside the session, a browser's own check): follow it.
            takeOver(QString());
        } else {
            // After the seed the person's own lists changed. Every changed type now naming the group's own application (`xdg-mime
            // default sanaga.desktop …`, Notes' own "open .md with Notes", `gio mime`) agrees with the seed: only the baseline moves
            // and the seeded entries stay. Any other value (xdg-settings, omarchy default browser, a browser's "make default") is the
            // person's choice: the seeded entries go and nothing seeds again.
            bool toOurs = true;
            for (const QString &t : g.types)
                toOurs = toOurs && (recorded(t) == nowOwn(t) || nowOwn(t) == g.desktopId);
            if (toOurs) {
                for (const QString &t : g.types)
                    state.insert(valueKey(t), nowOwn(t).isEmpty() ? QStringLiteral("-") : nowOwn(t));
                changedState = true;
                continue;
            }
            takeOver(g.desktopId);
        }
    }
    const bool removals = removed != listOriginal;
    const bool additions = list != removed;
    if (!changedState && !removals && !additions)
        return false;
    if (removals && !writeWhole(listPath, removed))
        return false;
    if (changedState) {
        QStringList keys = state.keys();
        keys.sort();
        QString out = QStringLiteral("# Written by grassfield-files --seed-default-apps, the xdg-settings stand-in and Settings > Desktop & Dock (ADR-0055 D-6)\n");
        for (const QString &k : std::as_const(keys))
            out += k + QLatin1Char('=') + state.value(k) + QLatin1Char('\n');
        if (!writeWhole(stateFile, out))
            return false;
    }
    if (additions && !writeWhole(listPath, list))
        return false;
    return true;
}

bool writeSessionDefaults(const QString &path, const QStringList &types, const QString &desktopId)
{
    if (!QDir::isAbsolutePath(path) || types.isEmpty() || !validId(desktopId))
        return false;
    for (const QString &type : types) {
        if (!validType(type))
            return false;
    }
    // A regular file of a sane size in UTF-8 (one that is not valid UTF-8 is left as it is: rewriting it would re-encode bytes
    // that are not Grassfield's), never a symbolic link: the save would go through it to whatever file it names (a dotfile
    // manager's, another program's), and the session's list is Grassfield's own file (review of the Default Apps change).
    QString text;
    if (QFileInfo(path).isSymLink() || !readListFile(path, true, &text))
        return false;
    QString next = text;
    for (const QString &type : types)
        next = withDefault(next, type, desktopId);
    const QHash<QString, QString> now = defaults(next);
    for (const QString &type : types) {
        if (now.value(type) != desktopId)
            return false;
    }
    if (next == text)
        return true;
    if (!QDir().mkpath(QFileInfo(path).absolutePath()))
        return false;
    QSaveFile out(path);
    return out.open(QIODevice::WriteOnly) && out.write(next.toUtf8()) >= 0 && out.commit();
}

QString terminalListText(const QString &desktopId)
{
    if (!validId(desktopId))
        return QString();
    return QStringLiteral("# The Grassfield session's terminal (Settings > Desktop & Dock > Default Apps), read by xdg-terminal-exec before\n"
                          "# xdg-terminals.list in this session only; the Omarchy session keeps its own choice.\n")
        + desktopId + QLatin1Char('\n');
}
} // namespace DefaultApps
