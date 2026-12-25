// A person's own shader over the panes (docs/specs/terminal.md TM27): a fragment shader in the form of shadertoy.com, with the inputs
// Ghostty adds for the cursor and the colours. Qt's own tool compiles it into the cache; qml/ShaderPass.qml draws with it.
#pragma once

#include <QColor>
#include <QFileSystemWatcher>
#include <QObject>
#include <QPointer>
#include <QProcess>
#include <QUrl>

namespace terminal {

class ShaderFile : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QUrl url READ url NOTIFY changed)            // what ShaderEffect draws with, empty for none
    Q_PROPERTY(bool moves READ moves NOTIFY changed)        // what it draws changes with the time
    Q_PROPERTY(QString problem READ problem NOTIFY changed) // why the chosen file is not in use, in words

public:
    ShaderFile(const QString &cache, const QString &compiler, QObject *parent = nullptr);
    ~ShaderFile() override;

    QUrl url() const { return m_url; }
    bool moves() const { return m_moves; }
    QString problem() const { return m_problem; }

    // Compiles the file, empty for none, unless it was already, and again when it changes.
    void load(const QString &file);
    // The colours of `iPalette`.
    void setPalette(const QList<QColor> &palette);

    static QString installedCompiler();
    // The file's text as a whole shader for Qt.
    static QByteArray wrapped(const QByteArray &source, const QList<QColor> &palette);
    // The first thing the compiler said against it: "Line 3: 'colour' : undeclared identifier".
    static QString firstError(const QByteArray &said);

    static constexpr qint64 kFileMax = 1024 * 1024;

signals:
    void changed();

private:
    void read();
    void compile(const QByteArray &text, const QString &out);
    void show(const QUrl &url, const QString &problem);

    QString m_cache, m_compiler, m_file, m_problem;
    QList<QColor> m_palette;
    bool m_moves = false, m_usesPalette = false;
    QUrl m_url;
    QPointer<QProcess> m_running;
    QFileSystemWatcher m_watcher;
};

} // namespace terminal
