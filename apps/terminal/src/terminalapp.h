// What the Terminal's windows ask of the system (docs/specs/terminal.md): sessions with their settings, the clipboard, links, print,
// theme files, the windows to bring back. The windows, tabs and panes themselves are QML's (qml/Main.qml); a session belongs to this
// object, so it outlives the item that shows it.
#pragma once

#include "announcer.h"
#include "droppedfiles.h"
#include "keys.h"
#include "session.h"
#include "shaderfile.h"
#include "shellcommand.h"
#include "shellscope.h"
#include "terminalsettings.h"
#include "windowstate.h"

#include <QThreadPool>
#include <QFileSystemWatcher>
#include <QObject>
#include <QTimer>
#include <QUrl>
#include <QVariantMap>

namespace terminal {

// What this process was started for.
struct Launch {
    Environment environment; // the session's own, before the app changed anything in it
    QList<QByteArray> command;
    QString title;
    bool hold = false;
    // A process for one command, one identity or --hold (ADR-0102 section 4): it takes no request of the bus and keeps no windows.
    bool single = false;
};

class TerminalApp : public QObject
{
    Q_OBJECT
    // Appearance, accessibility, density… of grassfield.json, by the names qml/Theme.qml gives to Appearance.
    Q_PROPERTY(QVariantMap appearance READ appearance NOTIFY appearanceChanged)
    Q_PROPERTY(terminal::TerminalSettings *settings READ settings CONSTANT)
    Q_PROPERTY(terminal::Keys *keys READ keys CONSTANT)
    Q_PROPERTY(terminal::ShaderFile *shader READ shader CONSTANT)
    Q_PROPERTY(QObject *focusWindow READ focusWindow NOTIFY focusWindowChanged)
    Q_PROPERTY(qint64 processId READ processId CONSTANT)
    Q_PROPERTY(bool single READ single CONSTANT)
    Q_PROPERTY(QString fixedTitle READ fixedTitle CONSTANT)

public:
    explicit TerminalApp(const Launch &launch, QObject *parent = nullptr);
    ~TerminalApp() override;

    QVariantMap appearance() const { return m_appearance; }
    TerminalSettings *settings() { return &m_settings; }
    Keys *keys() { return &m_keys; }
    ShaderFile *shader() { return &m_shader; }
    QObject *focusWindow() const;
    qint64 processId() const;
    bool single() const { return m_launch.single; }
    QString fixedTitle() const { return m_launch.title; }

    // A pane's program in `directory` (the home folder when empty): the person's shell, or with `launched` the command this process
    // was started for. It starts when its view gives it a size. `text`: what the pane held, brought back.
    Q_INVOKABLE terminal::Session *newSession(const QString &directory, bool launched, const QString &text);
    Q_INVOKABLE void endSession(terminal::Session *session);
    // A folder as a person reads it: "~/Projects".
    Q_INVOKABLE static QString shownPath(const QString &directory);
    Q_INVOKABLE static QString localPath(const QUrl &url) { return url.toLocalFile(); }

    // Whether a theme file's ground is dark; `otherwise` without a file or a ground in it.
    Q_INVOKABLE bool isDark(const QString &themeFile, bool otherwise) const;
    // Gives every session its colours: `own` by name (foreground, background, cursor, cursorText, selection, selectedText, ansi: the
    // sixteen, dark: the appearance they are for) with a theme file's in their place where it has some. Returns the colours in use,
    // for the views.
    Q_INVOKABLE QVariantMap setColors(const QVariantMap &own, const QString &themeFile);
    // The theme files there are: [{name, file}], by name.
    Q_INVOKABLE QVariantList themes() const;
    Q_INVOKABLE bool isTheme(const QString &file) const;
    Q_INVOKABLE QStringList fixedFamilies() const;

    // Opens a web or mail address, shows a file in Files; anything else is copied: "opened", "shown", "copied", or "" when it failed.
    Q_INVOKABLE QString followLink(const QString &address);
    // Where an address really goes, to be shown first.
    Q_INVOKABLE static QString linkText(const QString &address);
    Q_INVOKABLE void copyText(const QString &text);
    Q_INVOKABLE bool copy(terminal::Session *session, bool styled);
    // Ask José… about what is selected (apps/shellcall.h). She never runs anything here.
    Q_INVOKABLE void askJose(terminal::Session *session) const;
    Q_INVOKABLE bool canPaste() const;
    // What a paste gives a program: the text, or the paths of copied files, quoted for the shell in front in `into`.
    Q_INVOKABLE QString clipboardText(terminal::Session *into = nullptr) const;
    Q_INVOKABLE QString quoted(const QList<QUrl> &urls, terminal::Session *into) const;
    // The files of the drop being delivered, as `pane`'s dropRead(text) takes them: quoted for `into`, "" when nothing names them. Now, or once
    // the documents portal has said which they are (apps/droppedfiles.h); nothing is waited for. `urls`: what Qt read of the drop.
    Q_INVOKABLE void dropFiles(const QList<QUrl> &urls, terminal::Session *into, QObject *pane);
    // Pastes into a session: "sent", "asks" (its text could run by itself: ask, then paste with `sure`), "" for nothing.
    Q_INVOKABLE QString paste(terminal::Session *session, const QString &text, bool sure);
    Q_INVOKABLE bool printText(terminal::Session *session);
    // What a print takes of `text`: without the blank end, and its last kPrintLines lines when it has more (`cut`).
    static constexpr int kPrintLines = 20000;
    static QString printedText(QString text, bool *cut = nullptr);
    // The PDF of a print, made on a worker thread; empty when it could not be made.
    static QByteArray printedPdf(const QString &text, const QString &title);

    // The windows to bring back, at the start of the session's Terminal, and the ones there are now.
    Q_INVOKABLE QVariantList savedWindows();
    Q_INVOKABLE void saveWindows(const QVariantList &windows);
    Q_INVOKABLE QString heldText(terminal::Session *session) const;
    // Log Out, Restart or Shut Down is closing the windows (packaging/bin/grassfield-session-end).
    Q_INVOKABLE static bool sessionEnding();

    // The status of the command this process was started for.
    int exitCode() const { return m_exitCode; }

    static QString quotedPath(const QString &path, const QString &shell = {});
    static QStringList themeFolders();

signals:
    void appearanceChanged();
    void focusWindowChanged();
    void paneAsked(terminal::Session *session);
    void failed(const QString &message);

private:
    void readAppearance();
    void applySettings();
    void apply(Session *session) const;
    void shareMemory();

    Launch m_launch;
    TerminalSettings m_settings;
    Keys m_keys;
    WindowState m_state;
    ShaderFile m_shader;
    ShellScopes m_scopes;
    Announcer m_announcer;
    SessionColors m_colors;
    QList<Session *> m_sessions;
    QVariantMap m_appearance;
    QFileSystemWatcher m_watcher;
    QTimer m_autoTimer;
    bool m_autoAppearance = false, m_macDevice = false;
    int m_exitCode = 0;
    grassfield::apps::DroppedFiles m_dropped{this};
    QThreadPool m_printer; // last: gone, with the print it makes, before the rest
};

} // namespace terminal
