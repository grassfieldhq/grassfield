#include "shaderfile.h"

#include <QCryptographicHash>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QLibraryInfo>
#include <QRegularExpression>
#include <QTemporaryDir>
#include <QTimer>

#include <ghostty/vt.h>

namespace terminal {

namespace {

constexpr int kCompileMs = 20000;
constexpr int kKept = 16; // compiled files in the cache

// Every input of the shader by the name it has there. The members of the block are ShaderPass.qml's properties; the arrays, which
// ShaderEffect cannot fill, are made of them.
const char kBefore[] = R"(#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 gf_color;
layout(std140, binding = 0) uniform gf_inputs {
    mat4 qt_Matrix;
    float qt_Opacity;
    float iTime;
    float iTimeDelta;
    float iFrameRate;
    int iFrame;
    float iTimeCursorChange;
    float iTimeFocus;
    int iFocus;
    int iCursorVisible;
    int iCurrentCursorStyle;
    int iPreviousCursorStyle;
    vec3 iResolution;
    vec4 iMouse;
    vec4 iDate;
    vec4 iCurrentCursor;
    vec4 iPreviousCursor;
    vec4 iCurrentCursorColor;
    vec4 iPreviousCursorColor;
    vec4 backgroundColor;
    vec4 foregroundColor;
    vec4 cursorColor;
    vec4 cursorTextColor;
    vec4 selectionColor;
    vec4 selectedTextColor;
};
layout(binding = 1) uniform sampler2D iChannel0;
#define iBackgroundColor backgroundColor.rgb
#define iForegroundColor foregroundColor.rgb
#define iCursorColor cursorColor.rgb
#define iCursorText cursorTextColor.rgb
#define iSelectionBackgroundColor selectionColor.rgb
#define iSelectionForegroundColor selectedTextColor.rgb
#define iChannelTime float[4](iTime, 0.0, 0.0, 0.0)
#define iChannelResolution vec3[4](iResolution, vec3(0.0), vec3(0.0), vec3(0.0))
#define iSampleRate 44100.0
#define CURSORSTYLE_BLOCK 0
#define CURSORSTYLE_BLOCK_HOLLOW 1
#define CURSORSTYLE_BAR 2
#define CURSORSTYLE_UNDERLINE 3
#define CURSORSTYLE_LOCK 4
#define texture2D texture
)";

// Opaque whatever the file says of the fourth value: there is a window behind, not a page.
const char kAfter[] = R"(
void main()
{
    vec4 color = vec4(0.0, 0.0, 0.0, 1.0);
    mainImage(color, vec2(qt_TexCoord0.x, 1.0 - qt_TexCoord0.y) * iResolution.xy);
    gf_color = vec4(color.rgb, 1.0) * qt_Opacity;
}
)";

bool names(const QByteArray &source, const char *pattern)
{
    return QRegularExpression(QStringLiteral("\\b(?:%1)\\b").arg(QLatin1String(pattern))).match(QString::fromUtf8(source)).hasMatch();
}

} // namespace

ShaderFile::ShaderFile(const QString &cache, const QString &compiler, QObject *parent)
    : QObject(parent)
    , m_cache(cache)
    , m_compiler(compiler)
{
    connect(&m_watcher, &QFileSystemWatcher::fileChanged, this, [this] { QTimer::singleShot(200, this, &ShaderFile::read); }); // an editor's save is several steps
}

ShaderFile::~ShaderFile()
{
    if (m_running)
        m_running->disconnect(this);
}

QString ShaderFile::installedCompiler()
{
    return QLibraryInfo::path(QLibraryInfo::BinariesPath) + QStringLiteral("/qsb");
}

QByteArray ShaderFile::wrapped(const QByteArray &source, const QList<QColor> &palette)
{
    QByteArray out(kBefore);
    if (names(source, "iPalette")) {
        GhosttyColorRgb standard[256];
        ghostty_color_palette_default(standard);
        out += "const vec3 iPalette[256] = vec3[256](";
        for (int i = 0; i < 256; ++i) {
            const QColor c = i < palette.size() ? palette.at(i) : QColor(standard[i].r, standard[i].g, standard[i].b);
            out += (i ? ",vec3(" : "vec3(") + QByteArray::number(c.redF(), 'f', 4) + ',' + QByteArray::number(c.greenF(), 'f', 4) + ',' + QByteArray::number(c.blueF(), 'f', 4) + ')';
        }
        out += ");\n";
    }
    return out + "#line 1\n" + source + kAfter;
}

QString ShaderFile::firstError(const QByteArray &said)
{
    static const QRegularExpression line(QStringLiteral("ERROR: [^\\n]*?:(\\d+): ([^\\n]+)"));
    const QRegularExpressionMatch m = line.match(QString::fromUtf8(said));
    return m.hasMatch() ? tr("Line %1: %2").arg(m.captured(1), m.captured(2).trimmed().left(200)) : QString();
}

void ShaderFile::load(const QString &file)
{
    if (file == m_file)
        return;
    if (!m_file.isEmpty())
        m_watcher.removePath(m_file);
    m_file = file;
    read();
}

void ShaderFile::setPalette(const QList<QColor> &palette)
{
    if (palette == m_palette)
        return;
    m_palette = palette;
    if (m_usesPalette)
        read();
}

void ShaderFile::read()
{
    if (m_running) {
        m_running->disconnect(this);
        m_running->kill();
        m_running->deleteLater();
    }
    m_usesPalette = false;
    if (m_file.isEmpty()) {
        show({}, {});
        return;
    }
    QFile file(m_file);
    if (!file.open(QIODevice::ReadOnly)) {
        show({}, tr("The file can’t be opened."));
        return;
    }
    if (!m_watcher.files().contains(m_file)) // a save that replaces the file ends the watch
        m_watcher.addPath(m_file);
    const QByteArray source = file.read(kFileMax + 1);
    if (source.size() > kFileMax || !names(source, "mainImage")) {
        show({}, tr("The file is not a shader Terminal can use: it has no “mainImage”."));
        return;
    }
    m_usesPalette = names(source, "iPalette");
    m_moves = names(source, "iTime|iTimeDelta|iFrame|iFrameRate|iTimeCursorChange|iTimeFocus|iChannelTime");
    const QByteArray text = wrapped(source, m_palette);
    const QString out = m_cache + QLatin1Char('/') + QString::fromLatin1(QCryptographicHash::hash(text + qVersion(), QCryptographicHash::Sha256).toHex()) + QStringLiteral(".qsb");
    if (QFileInfo::exists(out))
        show(QUrl::fromLocalFile(out), {});
    else
        compile(text, out);
}

void ShaderFile::compile(const QByteArray &text, const QString &out)
{
    if (!QFileInfo(m_compiler).isExecutable()) {
        show({}, tr("Shaders need the package “qt6-shadertools”, which is not installed."));
        return;
    }
    // A folder of its own, gone with the attempt: another Terminal may be compiling the same shader.
    QDir().mkpath(m_cache);
    const auto place = std::make_shared<QTemporaryDir>(m_cache + QStringLiteral("/XXXXXX"));
    const QString source = place->filePath(QStringLiteral("shader.frag")), made = place->filePath(QStringLiteral("shader.qsb"));
    QFile file(source);
    if (!place->isValid() || !file.open(QIODevice::WriteOnly) || file.write(text) != text.size()) {
        show({}, tr("The shader couldn’t be prepared: its files can’t be written."));
        return;
    }
    file.close();
    auto *tool = new QProcess(this);
    m_running = tool;
    tool->setProcessChannelMode(QProcess::MergedChannels);
    connect(tool, &QProcess::finished, this, [this, tool, place, made, out](int code, QProcess::ExitStatus status) {
        const QByteArray said = tool->readAll();
        tool->deleteLater();
        if (status == QProcess::NormalExit && code == 0 && (QFile::rename(made, out) || QFileInfo::exists(out))) {
            const QFileInfoList all = QDir(m_cache).entryInfoList({QStringLiteral("*.qsb")}, QDir::Files, QDir::Time);
            for (qsizetype i = kKept; i < all.size(); ++i)
                QFile::remove(all.at(i).filePath());
            show(QUrl::fromLocalFile(out), {});
            return;
        }
        const QString error = firstError(said);
        show({}, error.isEmpty() ? tr("The shader can’t be used.") : error);
    });
    connect(tool, &QProcess::errorOccurred, this, [this, tool](QProcess::ProcessError error) {
        if (error != QProcess::FailedToStart)
            return;
        tool->deleteLater();
        show({}, tr("The shader can’t be used."));
    });
    QTimer::singleShot(kCompileMs, tool, &QProcess::kill);
    tool->start(m_compiler, {QStringLiteral("--glsl"), QStringLiteral("300 es,330"), QStringLiteral("-o"), made, source});
}

void ShaderFile::show(const QUrl &url, const QString &problem)
{
    m_url = url;
    m_problem = problem;
    if (url.isEmpty())
        m_moves = false;
    emit changed();
}

} // namespace terminal
