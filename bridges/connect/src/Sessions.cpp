#include "Sessions.h"

#include "Timers.h"

#include <QDir>
#include <QFileInfo>
#include <QLocale>
#include <QRandomGenerator>
#include <QRegularExpression>
#include <QUrl>

#include <algorithm>

namespace gf::connect {

    namespace {
        QString freshId() { return QStringLiteral("%1").arg(QRandomGenerator::system()->generate64(), 16, 16, QLatin1Char('0')); }

        // The engine gives a file whose name is taken another one: "a.pdf" comes as "a (1).pdf".
        bool isNamed(const QString& received, const QString& name) {
            if (received == name)
                return true;
            static const QRegularExpression number(QStringLiteral(" ?\\([0-9]+\\)"));
            for (auto it = number.globalMatch(received); it.hasNext();) {
                const QRegularExpressionMatch match = it.next();
                if (received.left(match.capturedStart()) + received.mid(match.capturedEnd()) == name)
                    return true;
            }
            return false;
        }

        // Another computer's file system may keep whole seconds only.
        bool sameTime(qint64 a, qint64 b) { return qAbs(a - b) < 2000; }
    }

    Sessions::Sessions(Engine& engine, Notices& notices, Shown& shown, const Transfers& transfers, const QString& home, QObject* parent)
        : QObject(parent), m_engine(engine), m_notices(notices), m_shown(shown), m_transfers(transfers), m_home(QDir::cleanPath(home)) {
        m_clock.start();
        connect(&m_engine, &Engine::told, this, [this](const QString& device, const QString& address) {
            if (const auto message = peerMessage(address))
                hear(device, *message);
        });
        connect(&m_engine, &Engine::changed, this, [this] {
            QStringList known = m_given.keys() + m_sessions.keys();
            for (const QString& device : std::as_const(known)) {
                const Device* now = m_engine.device(device);
                if (m_engine.running() && (!now || now->pairing != Pairing::Paired))
                    drop(device);
            }
        });
    }

    QString Sessions::nameOf(const QString& device) const {
        const Device* known = m_engine.device(device);
        return known ? known->name : QString();
    }

    void Sessions::tell(const QString& device, const PeerMessage& message, Engine::Done done) {
        const QString address = peerAddress(message);
        if (address.isEmpty())
            return done(QStringLiteral("failed"));
        m_engine.say(device, address, done);
    }

    // ---- what is said here, and waits for an answer --------------------------------------------------------------------------

    void Sessions::wait(const QString& id, const QString& device, Engine::Done done) {
        auto* timer = new QTimer(this);
        timer->setSingleShot(true);
        connect(timer, &QTimer::timeout, this, [this, id, device] { settle(id, device, QStringLiteral("silent")); });
        timer->start(kAnswerMs);
        m_waiting.insert(id, {device, std::move(done), timer});
    }

    void Sessions::settle(const QString& id, const QString& device, const QString& error) {
        const auto found = m_waiting.constFind(id);
        if (found == m_waiting.cend() || found->device != device)
            return;
        const Waiting waiting = m_waiting.take(id);
        retire(waiting.timer);
        waiting.done(error);
    }

    void Sessions::give(const QString& device, const QString& id, const QStringList& paths, bool session) {
        QList<Given>& given = m_given[device];
        given.prepend({id, paths, session, m_clock.elapsed()});
        if (given.size() > kMaxGiven)
            given.removeLast();
    }

    void Sessions::continueOn(const QString& device, const OpenWindow& window, Engine::Done answered) {
        // A menu has no place for what comes after the click: said in a notice.
        const auto done = [this, device, title = cleanText(window.title.isEmpty() ? window.name : window.title, 60), answered](const QString& error) {
            if (error == QLatin1String("nothing"))
                m_notices.say(tr("“%1” cannot be continued on “%2”").arg(title, nameOf(device)), tr("It shows nothing that another computer can open."));
            else if (!error.isEmpty())
                m_notices.say(tr("“%1” did not answer").arg(nameOf(device)), tr("Check that it is awake, and that files are allowed for this computer there, in Settings › Connect."));
            answered(error);
        };
        if (!m_engine.hearsUs(device))
            return done(QStringLiteral("unknown"));
        m_shown.ask(window.pid > 0 ? QList<qint64>{window.pid} : QList<qint64>(), [this, device, window, done](const QHash<qint64, QList<ShownWindow>>& all) {
            const QList<ShownWindow> windows = all.value(window.pid);
            const auto               key     = std::find_if(windows.cbegin(), windows.cend(), [](const ShownWindow& w) { return w.key; });
            QString                  path;
            const Item               item = itemOf(window, key == windows.cend() ? nullptr : &*key, &path);
            if (item.kind == Item::Kind::App)
                return done(QStringLiteral("nothing"));
            PeerMessage offer;
            offer.kind     = PeerMessage::Kind::Offer;
            offer.id       = freshId();
            offer.desktops = {{QString(), {item}}};
            give(device, offer.id, {path}, false);
            wait(offer.id, device, done);
            tell(device, offer, [this, id = offer.id, device](const QString& error) {
                if (!error.isEmpty())
                    settle(id, device, error);
            });
        });
    }

    void Sessions::ask(const QString& device, Engine::Done done) {
        PeerMessage question;
        question.kind = PeerMessage::Kind::Ask;
        question.id   = freshId();
        wait(question.id, device, done);
        tell(device, question, [this, id = question.id, device](const QString& error) {
            if (!error.isEmpty())
                settle(id, device, error);
        });
    }

    // ---- what the other computer says ----------------------------------------------------------------------------------------

    void Sessions::hear(const QString& device, const PeerMessage& message) {
        using Kind = PeerMessage::Kind;
        switch (message.kind) {
            case Kind::Offer: offered(device, message); break;
            case Kind::Got: settle(message.id, device, {}); break;
            case Kind::Ask: answerAsk(device, message.id); break;
            case Kind::Session: {
                const auto asked = m_waiting.constFind(message.id);
                if (asked == m_waiting.cend() || asked->device != device)
                    break; // nobody asked, or not any more
                m_sessions.insert(device, message);
                emit listed(device, message.id, message.desktops);
                settle(message.id, device, {});
                break;
            }
            case Kind::Fetch: fetched(device, message); break;
            case Kind::No: message.index < 0 ? settle(message.id, device, message.why) : refused(device, message); break;
        }
    }

    void Sessions::offered(const QString& device, const PeerMessage& message) {
        const Item    item     = message.desktops.first().items.first();
        const auto    standing = this->standing(item);
        const QString title    = item.title.isEmpty() ? item.name : item.title;
        QString       body;
        switch (item.kind) {
            // The address itself: a title says whatever its sender wants.
            case Item::Kind::Url: body = QUrl(item.url).host(QUrl::FullyEncoded); break;
            case Item::Kind::File:
                body = standing == Standing::Here ? tr("This computer has the same document.") : tr("%1, copied to Downloads when you open it.").arg(QLocale().formattedDataSize(item.size, 1, QLocale::DataSizeTraditionalFormat));
                break;
            case Item::Kind::Folder: body = standing == Standing::Here ? tr("The same folder on this computer.") : tr("This folder isn’t on this computer."); break;
            case Item::Kind::App: return;
        }
        const bool opens = standing != Standing::Absent;
        m_notices.offer(QStringLiteral("continue-") + device, tr("Continue “%1” from “%2”").arg(cleanText(title, 60), nameOf(device)), body, opens ? tr("Open") : QString(),
                        [this, device, id = message.id, item] { open(device, id, 0, item, true); },
                        [this, device, id = message.id] {
                            PeerMessage got;
                            got.kind = PeerMessage::Kind::Got;
                            got.id   = id;
                            tell(device, got);
                        });
    }

    void Sessions::answerAsk(const QString& device, const QString& id) {
        PeerMessage no;
        no.kind = PeerMessage::Kind::No;
        no.id   = id;
        const Device* known = m_engine.device(device);
        no.why  = !known || !known->granted.contains(QStringLiteral("session")) ? QStringLiteral("closed") : QStringLiteral("busy");
        // One question at a time from each: every app is asked for each.
        if (no.why == QLatin1String("closed") || !m_shell || std::any_of(m_asking.cbegin(), m_asking.cend(), [&device](const QString& d) { return d == device; }))
            return tell(device, no);
        m_asking.insert(id, device);
        QTimer::singleShot(kAnswerMs, this, [this, id] { m_asking.remove(id); });
        emit windowsWanted(id);
    }

    void Sessions::windows(const QString& id, const QList<OpenDesktop>& desktops) {
        const QString device = m_asking.value(id);
        if (device.isEmpty())
            return;
        QList<qint64> pids;
        for (const OpenDesktop& desktop : desktops) {
            for (const OpenWindow& window : desktop.windows) {
                if (window.pid > 0 && !pids.contains(window.pid))
                    pids.append(window.pid);
            }
        }
        m_shown.ask(pids, [this, id, device, desktops](QHash<qint64, QList<ShownWindow>> all) {
            m_asking.remove(id);
            PeerMessage session;
            QStringList paths;
            session.kind = PeerMessage::Kind::Session;
            session.id   = id;
            for (const OpenDesktop& desktop : desktops) {
                ItemDesktop told{desktop.name, {}};
                for (const OpenWindow& window : desktop.windows) {
                    if (paths.size() >= kMaxPeerItems)
                        break;
                    // An app's windows are told apart by their titles; the shell sees the app's name behind some of them.
                    QList<ShownWindow>& shown = all[window.pid];
                    const auto          same  = std::find_if(shown.cbegin(), shown.cend(), [&window](const ShownWindow& s) {
                        return window.title == s.title || window.title.startsWith(s.title + QStringLiteral(" \u2014 "));
                    });
                    const std::optional<ShownWindow> shows = same == shown.cend() ? std::nullopt : std::optional(*same);
                    if (shows)
                        shown.erase(same);
                    QString    path;
                    const Item item = itemOf(window, shows ? &*shows : nullptr, &path);
                    // Nothing there could open it, and the other computer refuses a list with such a thing in it.
                    if (item.kind == Item::Kind::App && item.app.isEmpty())
                        continue;
                    told.items.append(item);
                    paths.append(path);
                }
                if (!told.items.isEmpty() && session.desktops.size() < kMaxPeerDesktops)
                    session.desktops.append(told);
            }
            give(device, id, paths, true);
            tell(device, session);
        });
    }

    void Sessions::fetched(const QString& device, const PeerMessage& message) {
        PeerMessage no = message;
        no.kind        = PeerMessage::Kind::No;
        no.why         = QStringLiteral("gone");
        for (const Given& given : m_given.value(device)) {
            if (given.id != message.id || m_clock.elapsed() - given.at > kGivenMs)
                continue;
            const Device* known = m_engine.device(device);
            if (given.session && (!known || !known->granted.contains(QStringLiteral("session"))))
                no.why = QStringLiteral("closed");
            else if (const QString path = given.paths.value(message.index); !path.isEmpty() && QFileInfo(path).isFile() && QFileInfo(path).isReadable())
                return m_engine.shareFiles(device, {path}, [this, device, no](const QString& error) {
                    if (!error.isEmpty())
                        tell(device, no);
                });
        }
        tell(device, no);
    }

    void Sessions::refused(const QString& device, const PeerMessage& message) {
        const auto refused = stopAwaiting(device, message.id, message.index);
        if (!refused)
            return;
        m_notices.say(tr("“%1” did not come").arg(cleanText(refused->item.file, 60)),
                      message.why == QLatin1String("closed") ? tr("“%1” does not share its session with this computer any more.").arg(nameOf(device))
                                                              : tr("It is no longer where it was on “%1”.").arg(nameOf(device)));
    }

    // ---- opening here --------------------------------------------------------------------------------------------------------

    void Sessions::take(const QString& device, const QString& id, const QList<int>& items) {
        const auto session = m_sessions.constFind(device);
        if (session == m_sessions.cend() || session->id != id)
            return;
        const QList<Item> all = flat(session->desktops);
        for (const int index : items) {
            if (index >= 0 && index < all.size() && standing(all.at(index)) != Standing::Absent)
                open(device, id, index, all.at(index), false);
        }
    }

    void Sessions::open(const QString& device, const QString& id, int index, const Item& item, bool offer) {
        Opening opening{device, offer ? QString() : id, offer ? -1 : index, item, {}, false};
        if (item.kind == Item::Kind::App || item.kind == Item::Kind::Url)
            return emit opened(opening);
        opening.path = here(item);
        opening.safe = opensSafely(opening.path);
        if (!opening.path.isEmpty())
            return emit opened(opening);
        if (item.kind == Item::Kind::Folder)
            return;
        if (std::any_of(m_awaited.cbegin(), m_awaited.cend(), [&](const Awaited& a) { return a.device == device && a.id == id && a.index == index; }))
            return; // on its way
        auto* timer = new QTimer(this);
        timer->setSingleShot(true);
        const auto lost = [this, device, id, index] {
            if (const auto gone = stopAwaiting(device, id, index))
                m_notices.say(tr("“%1” did not come").arg(cleanText(gone->item.file, 60)), tr("“%1” did not send it.").arg(nameOf(device)));
        };
        connect(timer, &QTimer::timeout, this, [this, timer, lost] {
            // One that has begun to come takes the time it takes.
            m_transfers.receiving() ? timer->start(kArrivalMs) : lost();
        });
        timer->start(kArrivalMs);
        m_awaited.append({device, id, index, item, offer, timer});
        PeerMessage fetch;
        fetch.kind  = PeerMessage::Kind::Fetch;
        fetch.id    = id;
        fetch.index = index;
        tell(device, fetch, [lost](const QString& error) {
            if (!error.isEmpty())
                lost();
        });
    }

    std::optional<Sessions::Awaited> Sessions::stopAwaiting(const QString& device, const QString& id, int index) {
        const auto found = std::find_if(m_awaited.cbegin(), m_awaited.cend(), [&](const Awaited& a) { return a.device == device && a.id == id && a.index == index; });
        if (found == m_awaited.cend())
            return std::nullopt;
        const Awaited awaited = *found;
        retire(awaited.timer);
        m_awaited.erase(found);
        return awaited;
    }

    bool Sessions::arrived(const QString& device, const QString& path) {
        const QFileInfo file(path);
        // By its name: it may have been saved again there since it was named.
        const auto found = std::find_if(m_awaited.cbegin(), m_awaited.cend(), [&](const Awaited& a) { return a.device == device && isNamed(file.fileName(), a.item.file); });
        if (found == m_awaited.cend())
            return false;
        const Awaited awaited = *stopAwaiting(device, found->id, found->index);
        emit opened({device, awaited.offer ? QString() : awaited.id, awaited.offer ? -1 : awaited.index, awaited.item, path, opensSafely(path)});
        return true;
    }

    void Sessions::drop(const QString& device) {
        m_given.remove(device);
        m_sessions.remove(device);
        m_awaited.removeIf([&device](const Awaited& a) {
            if (a.device != device)
                return false;
            retire(a.timer);
            return true;
        });
    }

    // ---- items ---------------------------------------------------------------------------------------------------------------

    QString Sessions::here(const Item& item) const {
        if (item.home.isEmpty())
            return {};
        const QString   path = QDir::cleanPath(m_home + QLatin1Char('/') + item.home);
        const QFileInfo info(path);
        if (item.kind == Item::Kind::Folder)
            return info.isDir() && info.isReadable() ? path : QString();
        return info.isFile() && info.isReadable() && info.size() == item.size && sameTime(info.lastModified().toMSecsSinceEpoch(), item.modified) ? path : QString();
    }

    Standing Sessions::standing(const Item& item) const {
        switch (item.kind) {
            case Item::Kind::File: return here(item).isEmpty() ? Standing::Copy : Standing::Here;
            case Item::Kind::Folder: return here(item).isEmpty() ? Standing::Absent : Standing::Here;
            default: return Standing::Here;
        }
    }

    Item Sessions::itemOf(const OpenWindow& window, const ShownWindow* shows, QString* path) const {
        Item item;
        item.app   = isAppId(window.app) ? window.app : QString();
        item.name  = window.name;
        item.title = shows ? shows->title : window.title;
        const QString   address = shows && !shows->url.isEmpty() ? shows->url : window.url;
        const QUrl      url(address);
        const QFileInfo info(url.isLocalFile() ? QDir::cleanPath(url.toLocalFile()) : QString());
        const QString   full = info.filePath();
        if (const QString web = webAddress(address); !web.isEmpty()) {
            item.kind = Item::Kind::Url;
            item.url  = web;
        } else if (url.isLocalFile() && info.isReadable() && (info.isFile() || info.isDir())) {
            const QString home = full == m_home ? QStringLiteral(".") : full.startsWith(m_home + QLatin1Char('/')) ? full.mid(m_home.size() + 1) : QString();
            const bool    said = isHomePath(home);
            if (info.isDir() && said) {
                item.kind = Item::Kind::Folder;
                item.home = home;
            } else if (info.isFile()) {
                item.kind     = Item::Kind::File;
                item.home     = said ? home : QString();
                item.file     = info.fileName();
                item.size     = info.size();
                item.modified = info.lastModified().toMSecsSinceEpoch();
                item.page     = shows ? shows->page : 0;
                *path         = full;
            }
        }
        return item;
    }

} // namespace gf::connect
