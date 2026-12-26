#include "filesearch.h"

#include "launchguard.h"
#include "runmode.h"
#include "taglogic.h"

#include <QDateTime>
#include <QDir>
#include <QElapsedTimer>
#include <QFile>
#include <QFileInfo>
#include <QMimeDatabase>
#include <QProcess>
#include <QRegularExpression>
#include <QSet>
#include <QStandardPaths>
#include <QUrl>

#include <algorithm>
#include <cerrno>
#include <deque>
#include <dirent.h>
#include <fcntl.h>
#include <memory>
#include <signal.h>
#include <sys/prctl.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <sys/xattr.h>
#include <utility>
#include <vector>

namespace
{
// Batches reach the view at least this often while matches come in, and at most this large (as the tag search).
constexpr int kBatchMs = 100;
constexpr int kBatchSize = 64;
// How often a wait on an index program looks at the cancel flag.
constexpr int kPollMs = 50;
// ripgrep reads many files: under what the user does meanwhile, on two threads.
constexpr int kReaderNice = 10;
constexpr int kReaderThreads = 2;
// Files named one by one to one ripgrep, and the length of their paths: under the kernel's limit for a command line.
constexpr int kReaderFiles = 2000;
constexpr qsizetype kReaderPaths = 512 * 1024;

QStringList readTags(const QByteArray &path)
{
    char value[4096];
    ssize_t n = ::lgetxattr(path.constData(), TagLogic::attributeName(), value, sizeof value);
    if (n >= 0)
        return TagLogic::parse(QByteArray(value, int(n)));
    if (errno != ERANGE)
        return {};
    const ssize_t size = ::lgetxattr(path.constData(), TagLogic::attributeName(), nullptr, 0);
    if (size <= 0 || size > 64 * 1024)
        return {};
    QByteArray big(int(size), Qt::Uninitialized);
    n = ::lgetxattr(path.constData(), TagLogic::attributeName(), big.data(), size_t(big.size()));
    return n >= 0 ? TagLogic::parse(big.left(int(n))) : QStringList();
}

// The paths an index program printed, one a line.
QStringList pathsIn(const QByteArray &output, bool uris)
{
    QStringList paths;
    static const QRegularExpression uri(QStringLiteral("(file://\\S+)"));
    static const QRegularExpression color(QStringLiteral("\\x1b\\[[0-9;]*m"));
    for (QString line : QString::fromUtf8(output).split(QLatin1Char('\n'))) {
        if (uris) {
            line.remove(color);
            const auto m = uri.match(line);
            if (!m.hasMatch())
                continue;
            const QUrl url = QUrl::fromEncoded(m.captured(1).toUtf8());
            if (url.isLocalFile())
                paths.append(url.toLocalFile());
        } else if (line.startsWith(QLatin1Char('/'))) {
            paths.append(line);
        }
        if (paths.size() >= FileSearch::kMaxResults)
            break;
    }
    return paths;
}

QDateTime fromStatx(const struct statx_timestamp &ts)
{
    return QDateTime::fromMSecsSinceEpoch(qint64(ts.tv_sec) * 1000 + ts.tv_nsec / 1000000);
}
} // namespace

QString FileSearch::homeRoot()
{
    const QString root = grassfield::apps::runmode::devValue("SEARCH_ROOT");
    return root.isEmpty() ? QDir::homePath() : root;
}

FileSearch::Settings FileSearch::settingsFor(const SearchLogic::Query &query, bool showHidden)
{
    Settings settings;
    settings.query = query;
    settings.root = homeRoot();
    settings.showHidden = showHidden;
    settings.localsearch = QStandardPaths::findExecutable(QStringLiteral("localsearch"));
    settings.plocate = QStandardPaths::findExecutable(QStringLiteral("plocate"));
    settings.ripgrep = QStandardPaths::findExecutable(QStringLiteral("rg"));
    settings.plocateDb = grassfield::apps::runmode::devValue("SEARCH_PLOCATE_DB");
    return settings;
}

FileSearch::FileSearch(quint64 generation, const Settings &settings)
    : m_generation(generation)
    , m_settings(settings)
{
    connect(this, &QThread::finished, this, &QObject::deleteLater);
}

FileSearch::Program FileSearch::indexed(const QString &text) const
{
    return {m_settings.localsearch,
            {QStringLiteral("search"), QStringLiteral("-f"), QStringLiteral("-l"), QString::number(kMaxResults), QStringLiteral("--"), text},
            true};
}

FileSearch::Program FileSearch::named(const QString &text) const
{
    QStringList arguments{QStringLiteral("-i"), QStringLiteral("-b"), QStringLiteral("-l"), QString::number(kMaxResults)};
    if (!m_settings.plocateDb.isEmpty())
        arguments << QStringLiteral("-d") << m_settings.plocateDb;
    return {m_settings.plocate, arguments << QStringLiteral("--") << text, false};
}

void FileSearch::runPrograms(const QList<Program> &programs, const std::function<void(int, const std::optional<QStringList> &)> &answered)
{
    struct Running {
        std::unique_ptr<QProcess> process;
        QByteArray output;
        QByteArray errors;
    };
    std::vector<Running> running(size_t(programs.size()));
    QElapsedTimer clock;
    clock.start();
    int left = 0;
    for (int i = 0; i < programs.size(); i++) {
        if (programs.at(i).path.isEmpty()) {
            answered(i, std::nullopt);
            continue;
        }
        auto process = std::make_unique<QProcess>();
        process->setProgram(programs.at(i).path);
        process->setArguments(programs.at(i).arguments);
        process->setStandardInputFile(QProcess::nullDevice());
        process->setChildProcessModifier([] { ::prctl(PR_SET_PDEATHSIG, SIGKILL); });
        process->start(QIODevice::ReadOnly);
        running[size_t(i)].process = std::move(process);
        left++;
    }
    while (left > 0) {
        for (int i = 0; i < programs.size(); i++) {
            Running &r = running[size_t(i)];
            if (!r.process)
                continue;
            r.process->waitForReadyRead(kPollMs / left);
            r.output += r.process->readAllStandardOutput();
            r.errors += r.process->readAllStandardError().left(4096);
            const bool over = r.process->state() == QProcess::NotRunning;
            if (!over && !cancelled() && clock.elapsed() <= kProgramMs && r.output.size() <= kMaxOutput)
                continue;
            if (!over) {
                r.process->kill();
                r.process->waitForFinished(kPollMs);
            }
            // plocate and localsearch end with 1 when nothing matched; an error (no database, no index service) says why on stderr.
            const bool failed = !over || r.process->error() == QProcess::FailedToStart || r.process->exitStatus() != QProcess::NormalExit
                || r.process->exitCode() > 1 || (r.process->exitCode() == 1 && !r.errors.trimmed().isEmpty());
            r.process.reset();
            left--;
            if (cancelled())
                return;
            answered(i, failed ? std::nullopt : std::optional(pathsIn(r.output, programs.at(i).uris)));
        }
    }
}

bool FileSearch::readTexts(const QStringList &targets, const QString &phrase, const QElapsedTimer &clock,
                           const std::function<void(const QStringList &)> &read)
{
    if (m_settings.ripgrep.isEmpty())
        return false;
    // The files are not to be trusted (R-6.13.6): no configuration of the user's (it can name a program to run on each file), no
    // archive opened, no link followed, no file mapped in memory; the phrase is text, never a pattern.
    QStringList arguments{QStringLiteral("--no-config"), QStringLiteral("--no-pre"), QStringLiteral("--no-search-zip"), QStringLiteral("--no-follow"),
                          QStringLiteral("--no-mmap"), QStringLiteral("--one-file-system"), QStringLiteral("--no-ignore"), QStringLiteral("--no-messages"),
                          QStringLiteral("--files-with-matches"), QStringLiteral("--null"), QStringLiteral("--ignore-case"), QStringLiteral("--fixed-strings"),
                          QStringLiteral("--color=never"), QStringLiteral("--threads=%1").arg(kReaderThreads),
                          QStringLiteral("--max-depth=%1").arg(kMaxDepth + 1), QStringLiteral("--max-filesize=%1").arg(QLatin1String(kMaxTextSize))};
    if (m_settings.showHidden)
        arguments << QStringLiteral("--hidden");
    arguments << QStringLiteral("--regexp=") + phrase << QStringLiteral("--") << targets;

    QProcess process;
    process.setProgram(m_settings.ripgrep);
    process.setArguments(arguments);
    process.setStandardInputFile(QProcess::nullDevice());
    process.setStandardErrorFile(QProcess::nullDevice());
    process.setChildProcessModifier([] {
        ::setpriority(PRIO_PROCESS, 0, kReaderNice);
        ::prctl(PR_SET_PDEATHSIG, SIGKILL);
    });
    process.start(QIODevice::ReadOnly);
    QByteArray pending;
    qint64 total = 0;
    for (;;) {
        process.waitForReadyRead(kPollMs);
        const bool over = process.state() == QProcess::NotRunning;
        const QByteArray output = process.readAllStandardOutput();
        total += output.size();
        pending += output;
        QStringList paths;
        for (qsizetype end = pending.indexOf('\0'); end >= 0; end = pending.indexOf('\0')) {
            paths.append(QFile::decodeName(pending.left(end)));
            pending.remove(0, end + 1);
        }
        if (cancelled())
            break;
        if (!paths.isEmpty())
            read(paths);
        if (over)
            return process.error() != QProcess::FailedToStart && process.exitStatus() == QProcess::NormalExit;
        if (m_lacks)
            break;
        if (clock.elapsed() > kContentsMs || total > kMaxOutput) {
            m_lacks |= TooManyItems;
            break;
        }
    }
    process.kill();
    process.waitForFinished(kPollMs);
    return true;
}

bool FileSearch::inScope(const QString &path, const QString &base) const
{
    const QString clean = QDir::cleanPath(path);
    const QString root = QDir::cleanPath(base);
    if (!clean.startsWith(root + QLatin1Char('/')))
        return false;
    // Never what an Expand or Compress is still writing (".grassfield-expand-…": not marked yet), hidden items shown or not.
    if (LaunchGuard::insideStaging(clean.mid(root.size() + 1)))
        return false;
    if (m_settings.showHidden)
        return true;
    const QStringList segments = clean.mid(root.size() + 1).split(QLatin1Char('/'));
    return std::none_of(segments.cbegin(), segments.cend(), [](const QString &s) { return s.startsWith(QLatin1Char('.')); });
}

bool FileSearch::facts(const QByteArray &path, SearchLogic::Facts *out) const
{
    struct statx st;
    if (::statx(AT_FDCWD, path.constData(), AT_SYMLINK_NOFOLLOW, STATX_TYPE | STATX_SIZE | STATX_MTIME | STATX_ATIME | STATX_BTIME, &st) != 0)
        return false;
    // Symbolic links are never followed, and never results (the walk does not enter them either).
    if (S_ISLNK(st.stx_mode))
        return false;
    const int slash = path.lastIndexOf('/');
    out->name = QFile::decodeName(path.mid(slash + 1));
    out->isDir = S_ISDIR(st.stx_mode);
    out->size = out->isDir ? -1 : qint64(st.stx_size);
    out->modified = fromStatx(st.stx_mtime);
    out->opened = fromStatx(st.stx_atime);
    // A file system without birth times leaves Created unknown (a Created row then never holds).
    out->created = (st.stx_mask & STATX_BTIME) ? fromStatx(st.stx_btime) : QDateTime();
    if (out->isDir) {
        out->kind = FileLogic::KindCategory::Folder;
    } else {
        // The type from the name only (no read of the file): the same answer the listing gives before it looks inside.
        static thread_local QMimeDatabase mimes;
        const QMimeType type = mimes.mimeTypeForFile(out->name, QMimeDatabase::MatchExtension);
        out->kind = FileLogic::kindCategoryOf(QStringList{type.name()} + type.allAncestors(), false);
    }
    out->tags = readTags(path);
    return true;
}

void FileSearch::keep(const QString &path)
{
    if (m_kept.contains(path))
        return;
    m_kept.insert(path);
    m_batch.append(path);
    if (m_kept.size() >= kMaxResults)
        m_lacks |= TooManyResults;
    flush(false);
}

void FileSearch::flush(bool force)
{
    if (m_batch.isEmpty())
        return;
    const qint64 now = QDateTime::currentMSecsSinceEpoch();
    if (force || m_batch.size() >= kBatchSize || now - m_lastFlush >= kBatchMs) {
        emit found(m_generation, m_batch);
        m_batch.clear();
        m_lastFlush = now;
    }
}

QStringList FileSearch::textsOf(const QString &base)
{
    QStringList texts;
    QMimeDatabase mimes;
    walk(base, true, [&](const QString &path, const SearchLogic::Facts &f) {
        if (f.isDir || f.size > kMaxTextBytes)
            return;
        // By its name, like its kind; a name that says nothing ("README") may be text.
        const QMimeType type = mimes.mimeTypeForFile(f.name, QMimeDatabase::MatchExtension);
        if (type.isDefault() || type.inherits(QStringLiteral("text/plain")))
            texts.append(path);
    });
    return texts;
}

void FileSearch::walk(const QString &base, bool needFacts, const std::function<void(const QString &, const SearchLogic::Facts &)> &matched)
{
    const QByteArray root = QFile::encodeName(QDir::cleanPath(base));
    struct stat rootStat;
    // The folder itself may be reached through a link: it is the one the user opened.
    if (root.isEmpty() || ::stat(root.constData(), &rootStat) != 0 || !S_ISDIR(rootStat.st_mode))
        return;
    const SearchLogic::Query &query = m_settings.query;
    const QDateTime now = QDateTime::currentDateTime();
    struct Folder {
        QByteArray path;
        int depth;
    };
    std::deque<Folder> queue{{root, 0}};
    int visited = 0;
    bool deeper = false;
    while (!queue.empty() && !m_lacks && !cancelled()) {
        const Folder folder = queue.front();
        queue.pop_front();
        DIR *dir = ::opendir(folder.path.constData());
        if (!dir)
            continue;
        while (const dirent *entry = ::readdir(dir)) {
            if (cancelled() || m_lacks)
                break;
            const char *name = entry->d_name;
            if (name[0] == '.' && (name[1] == 0 || (name[1] == '.' && name[2] == 0)))
                continue;
            if (name[0] == '.' && (!m_settings.showHidden || LaunchGuard::insideStaging(QFile::decodeName(name))))
                continue;
            if (++visited > kMaxVisited) {
                m_lacks |= TooManyItems;
                break;
            }
            const QByteArray path = folder.path.endsWith('/') ? folder.path + name : folder.path + '/' + name;
            unsigned char type = entry->d_type;
            struct stat st;
            if (type == DT_UNKNOWN) {
                if (::lstat(path.constData(), &st) != 0)
                    continue;
                type = S_ISDIR(st.st_mode) ? DT_DIR : S_ISLNK(st.st_mode) ? DT_LNK : DT_REG;
            }
            if (type == DT_LNK)
                continue;
            const QString decoded = QFile::decodeName(name);
            // The name first: most entries end there without a stat.
            if (SearchLogic::textMatchesName(query.text, decoded)) {
                SearchLogic::Facts f;
                if (!needFacts || facts(path, &f)) {
                    if (!needFacts)
                        f.name = decoded;
                    if (SearchLogic::matchesCriteria(query, f, now))
                        matched(QFile::decodeName(path), f);
                }
            }
            if (type == DT_DIR && folder.depth >= kMaxDepth) {
                deeper = true;
            } else if (type == DT_DIR && !m_lacks) {
                if (::lstat(path.constData(), &st) == 0 && st.st_dev == rootStat.st_dev)
                    queue.push_back({path, folder.depth + 1});
            }
        }
        ::closedir(dir);
    }
    if (deeper)
        m_lacks |= TooManyItems;
}

void FileSearch::run()
{
    const SearchLogic::Query &query = m_settings.query;
    const QString base = query.inComputer() ? m_settings.root : query.folder.toLocalFile();
    const QDateTime now = QDateTime::currentDateTime();
    Backend backend = Walk;

    const auto check = [&](const QStringList &paths, bool names) {
        for (const QString &path : paths) {
            if (cancelled() || m_lacks)
                break;
            if (m_kept.contains(path) || !inScope(path, base))
                continue;
            SearchLogic::Facts f;
            if (!facts(QFile::encodeName(path), &f))
                continue;
            // The index matched the text in the name or the contents; plocate only matched one word of it.
            if (names && !SearchLogic::textMatchesName(query.text, f.name))
                continue;
            if (SearchLogic::matchesCriteria(query, f, now))
                keep(path);
        }
        flush(true);
    };

    // Contents rows: the files the index matched, and the text files that hold every row's words. Every path they name is
    // checked, so there is nothing left for the walk to find.
    const QStringList phrases = SearchLogic::contentsPhrases(query);
    if (!phrases.isEmpty()) {
        bool indexAnswered = false;
        QSet<QString> matched;
        runPrograms({indexed(phrases.join(QLatin1Char(' ')))}, [&](int, const std::optional<QStringList> &paths) {
            indexAnswered = paths.has_value();
            if (paths) {
                matched = QSet<QString>(paths->cbegin(), paths->cend());
                check(*paths, true);
            }
        });
        // The typed text may be in the contents too: what the index matched for both.
        if (const QString term = SearchLogic::nameTerm(query); !matched.isEmpty() && !term.isEmpty()) {
            runPrograms({indexed(term)}, [&](int, const std::optional<QStringList> &paths) {
                QStringList both = paths.value_or(QStringList());
                both.removeIf([&matched](const QString &path) { return !matched.contains(path); });
                check(both, false);
            });
        }
        bool read = !m_settings.ripgrep.isEmpty() && !m_lacks && !cancelled();
        QStringList targets{QDir::cleanPath(base)};
        int missed = 0;
        if (read && query.inComputer()) {
            // All of the home folder may be more than there is time for: the files that the other rows keep, the nearest first, so
            // that the person's own documents are read before what programs keep deeper.
            targets = textsOf(base);
            // What the walk did not reach is said at the end: the files it gave are read all the same.
            missed = std::exchange(m_lacks, 0);
        }
        QElapsedTimer clock;
        clock.start();
        std::optional<QSet<QString>> held;
        for (qsizetype i = 0; read && i < phrases.size() && !cancelled(); i++) {
            const bool last = i == phrases.size() - 1;
            QSet<QString> found;
            for (qsizetype from = 0; read && from < targets.size() && !m_lacks && !cancelled();) {
                qsizetype to = from;
                for (qsizetype length = 0; to < targets.size() && to - from < kReaderFiles && length < kReaderPaths; to++)
                    length += QFile::encodeName(targets.at(to)).size();
                read = readTexts(targets.mid(from, to - from), phrases.at(i), clock, [&](const QStringList &paths) {
                    QStringList kept;
                    for (const QString &path : paths) {
                        if (!held || held->contains(path))
                            last ? kept.append(path) : void(found.insert(path));
                    }
                    check(kept, true);
                });
                from = to;
            }
            held = found;
        }
        m_lacks |= missed;
        if (cancelled())
            return;
        flush(true);
        if (!indexAnswered)
            m_lacks |= read ? OnlyTexts : NoContents;
        emit done(m_generation, indexAnswered ? Index : Walk, m_lacks);
        return;
    }

    if (query.inComputer()) {
        const QString term = SearchLogic::nameTerm(query);
        if (!term.isEmpty()) {
            runPrograms({indexed(term), named(term)}, [&](int program, const std::optional<QStringList> &paths) {
                if (!paths)
                    return;
                if (program == 0 && !paths->isEmpty())
                    backend = Index;
                else if (program == 1 && backend == Walk)
                    backend = Names;
                check(*paths, program == 1);
            });
        }
        if (cancelled())
            return;
    }
    // The disk completes what an index said: a file of this minute, a folder the index skips.
    walk(base, SearchLogic::needsFacts(query), [this](const QString &path, const SearchLogic::Facts &) { keep(path); });
    if (cancelled())
        return;
    flush(true);
    emit done(m_generation, backend, m_lacks);
}

FileSearchRunner::FileSearchRunner(QObject *parent)
    : QObject(parent)
{
}

FileSearchRunner::~FileSearchRunner()
{
    // The runner's owner is going away: the one place a short wait is fine (stop() never waits).
    FileSearch *search = m_search.data();
    stop();
    if (search)
        search->wait(kShutdownWaitMs);
}

void FileSearchRunner::start(const FileSearch::Settings &settings)
{
    stop();
    auto *search = new FileSearch(m_generation, settings);
    m_search = search;
    connect(search, &FileSearch::found, this, [this](quint64 generation, const QStringList &paths) {
        if (generation == m_generation)
            emit found(paths);
    });
    connect(search, &FileSearch::done, this, [this](quint64 generation, int backend, int lacks) {
        if (generation != m_generation)
            return;
        m_search.clear();
        emit done(backend, lacks);
    });
    Workers::track(search); // joined, bounded, at quit
    search->start(QThread::LowPriority);
}

void FileSearchRunner::stop()
{
    ++m_generation;
    FileSearch *search = m_search.data();
    m_search.clear();
    if (!search)
        return;
    disconnect(search, nullptr, this, nullptr);
    search->cancel();
    // Never waited for here: a new search starts on the GUI thread, and a walk in a slow system call (or a program poll)
    // can take longer than a frame to notice the flag. The superseded search ends by itself (it checks the flag at every
    // entry and every kPollMs), emits nothing (no connection is left) and deletes itself when its thread has finished
    // (the connection of its constructor).
}
