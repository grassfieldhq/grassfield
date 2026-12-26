#include "officesandbox.h"

#include "confine.h"

#include <QHash>
#include <QRegularExpression>

namespace preview::office {

std::optional<Format> formatOf(const QString &mimeType)
{
    static const QString writer = QStringLiteral("writer_pdf_Export");
    static const QString calc = QStringLiteral("calc_pdf_Export");
    static const QString impress = QStringLiteral("impress_pdf_Export");
    static const QString draw = QStringLiteral("draw_pdf_Export");
    static const QHash<QString, Format> formats = {
        {QStringLiteral("application/vnd.oasis.opendocument.text"), {QStringLiteral("odt"), QStringLiteral("writer8"), writer}},
        {QStringLiteral("application/vnd.oasis.opendocument.text-template"), {QStringLiteral("ott"), QStringLiteral("writer8_template"), writer}},
        {QStringLiteral("application/vnd.oasis.opendocument.text-flat-xml"), {QStringLiteral("fodt"), QStringLiteral("OpenDocument Text Flat XML"), writer}},
        {QStringLiteral("application/msword"), {QStringLiteral("doc"), QStringLiteral("MS Word 97"), writer}},
        {QStringLiteral("application/msword-template"), {QStringLiteral("dot"), QStringLiteral("MS Word 97 Vorlage"), writer}},
        {QStringLiteral("application/vnd.openxmlformats-officedocument.wordprocessingml.document"), {QStringLiteral("docx"), QStringLiteral("MS Word 2007 XML"), writer}},
        {QStringLiteral("application/vnd.openxmlformats-officedocument.wordprocessingml.template"), {QStringLiteral("dotx"), QStringLiteral("MS Word 2007 XML Template"), writer}},
        {QStringLiteral("application/vnd.ms-word.document.macroEnabled.12"), {QStringLiteral("docm"), QStringLiteral("MS Word 2007 XML VBA"), writer}},
        {QStringLiteral("application/rtf"), {QStringLiteral("rtf"), QStringLiteral("Rich Text Format"), writer}},
        {QStringLiteral("text/rtf"), {QStringLiteral("rtf"), QStringLiteral("Rich Text Format"), writer}},
        {QStringLiteral("application/vnd.oasis.opendocument.spreadsheet"), {QStringLiteral("ods"), QStringLiteral("calc8"), calc}},
        {QStringLiteral("application/vnd.oasis.opendocument.spreadsheet-template"), {QStringLiteral("ots"), QStringLiteral("calc8_template"), calc}},
        {QStringLiteral("application/vnd.oasis.opendocument.spreadsheet-flat-xml"), {QStringLiteral("fods"), QStringLiteral("OpenDocument Spreadsheet Flat XML"), calc}},
        {QStringLiteral("application/vnd.ms-excel"), {QStringLiteral("xls"), QStringLiteral("MS Excel 97"), calc}},
        {QStringLiteral("application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"), {QStringLiteral("xlsx"), QStringLiteral("Calc MS Excel 2007 XML"), calc}},
        {QStringLiteral("application/vnd.openxmlformats-officedocument.spreadsheetml.template"), {QStringLiteral("xltx"), QStringLiteral("Calc MS Excel 2007 XML Template"), calc}},
        {QStringLiteral("application/vnd.ms-excel.sheet.macroEnabled.12"), {QStringLiteral("xlsm"), QStringLiteral("Calc MS Excel 2007 VBA XML"), calc}},
        {QStringLiteral("application/vnd.ms-excel.sheet.binary.macroEnabled.12"), {QStringLiteral("xlsb"), QStringLiteral("Calc MS Excel 2007 Binary"), calc}},
        {QStringLiteral("application/vnd.oasis.opendocument.presentation"), {QStringLiteral("odp"), QStringLiteral("impress8"), impress}},
        {QStringLiteral("application/vnd.oasis.opendocument.presentation-template"), {QStringLiteral("otp"), QStringLiteral("impress8_template"), impress}},
        {QStringLiteral("application/vnd.oasis.opendocument.presentation-flat-xml"), {QStringLiteral("fodp"), QStringLiteral("OpenDocument Presentation Flat XML"), impress}},
        {QStringLiteral("application/vnd.ms-powerpoint"), {QStringLiteral("ppt"), QStringLiteral("MS PowerPoint 97"), impress}},
        {QStringLiteral("application/vnd.openxmlformats-officedocument.presentationml.presentation"), {QStringLiteral("pptx"), QStringLiteral("Impress MS PowerPoint 2007 XML"), impress}},
        {QStringLiteral("application/vnd.openxmlformats-officedocument.presentationml.slideshow"), {QStringLiteral("ppsx"), QStringLiteral("Impress MS PowerPoint 2007 XML AutoPlay"), impress}},
        {QStringLiteral("application/vnd.openxmlformats-officedocument.presentationml.template"), {QStringLiteral("potx"), QStringLiteral("Impress MS PowerPoint 2007 XML Template"), impress}},
        {QStringLiteral("application/vnd.ms-powerpoint.presentation.macroEnabled.12"), {QStringLiteral("pptm"), QStringLiteral("Impress MS PowerPoint 2007 XML VBA"), impress}},
        {QStringLiteral("application/vnd.oasis.opendocument.graphics"), {QStringLiteral("odg"), QStringLiteral("draw8"), draw}},
    };
    const auto it = formats.constFind(mimeType);
    return it == formats.constEnd() ? std::nullopt : std::optional<Format>(*it);
}

std::optional<Format> formatOf(const QString &mimeType, const QByteArray &start)
{
    const auto format = formatOf(mimeType);
    if (!format)
        return format;
    static const QStringList compound{QStringLiteral("doc"), QStringLiteral("dot"), QStringLiteral("xls"), QStringLiteral("ppt")};
    if (compound.contains(format->suffix)) {
        if (start.startsWith("{\\rtf") && format->filter == QLatin1String("writer_pdf_Export"))
            return formatOf(QStringLiteral("application/rtf"));
        return start.startsWith("\xD0\xCF\x11\xE0\xA1\xB1\x1A\xE1") ? format : std::nullopt;
    }
    if (format->suffix == QLatin1String("rtf"))
        return start.startsWith("{\\rtf") ? format : std::nullopt;
    if (format->reader.contains(QLatin1String("Flat XML")))
        return start.startsWith("<") || start.startsWith("\xEF\xBB\xBF<") ? format : std::nullopt;
    return start.startsWith("PK\x03\x04") ? format : std::nullopt;
}

QStringList command(const Format &format, const Descriptors &fds, bool scope, const QString &fonts, const QString &language)
{
    const auto number = [](qint64 value) { return QString::number(value); };
    QStringList out;
    if (scope)
        out << QStringLiteral("/usr/bin/systemd-run") << QStringLiteral("--user") << QStringLiteral("--scope") << QStringLiteral("--quiet") << QStringLiteral("--collect")
            << QStringLiteral("--property=MemoryMax=") + number(kScopeMemoryBytes) << QStringLiteral("--property=MemorySwapMax=0")
            << QStringLiteral("--property=TasksMax=") + number(kScopeTasks) << QStringLiteral("--");
    out << grassfield::apps::confine::bubblewrap(fds.calls);
    const auto variable = [&out](const char *name, const QString &value) { out << QStringLiteral("--setenv") << QLatin1String(name) << value; };
    variable("HOME", QStringLiteral("/tmp/home"));
    variable("SAL_USE_VCLPLUGIN", QStringLiteral("svp")); // it draws in memory: no display to look for
    static const QRegularExpression locale(QStringLiteral("\\A[A-Za-z]{1,8}(_[A-Za-z]{2})?(\\.[A-Za-z0-9-]{1,16})?(@[A-Za-z]{1,16})?\\z"));
    variable("LANG", locale.match(language).hasMatch() ? language : QStringLiteral("C.UTF-8"));
    // What it sees beside the system, all of it read only.
    const auto shown = [&out](const char *how, const QString &path) { out << QLatin1String(how) << path << path; };
    for (const char *path : {"/etc/fonts", "/etc/libreoffice", "/var/cache/fontconfig"})
        shown("--ro-bind-try", QLatin1String(path));
    out << QStringLiteral("--size") << number(kFolderBytes) << QStringLiteral("--tmpfs") << QStringLiteral("/tmp");
    out << QStringLiteral("--dir") << QStringLiteral("/tmp/home");
    if (!fonts.isEmpty())
        out << QStringLiteral("--ro-bind-try") << fonts << QStringLiteral("/tmp/home/.local/share/fonts");
    out << QStringLiteral("--file") << number(fds.settings) << QStringLiteral("/tmp/profile/user/registrymodifications.xcu");
    const QString document = QStringLiteral("/tmp/document.") + format.suffix;
    out << QStringLiteral("--ro-bind-fd") << number(fds.document) << document;
    // bubblewrap's own root and /dev are folders in memory without a bound: closed once they are made.
    out << QStringLiteral("--remount-ro") << QStringLiteral("/dev") << QStringLiteral("--remount-ro") << QStringLiteral("/") << QStringLiteral("--chdir") << QStringLiteral("/tmp");
    // $1: the most processes. In the sandbox's own user namespace: outside, the user's whole session would count.
    // $2: the filter that reads. $3: the one that writes, and its options. $4: the document. Only the pages go to the standard output.
    out << QStringLiteral("/usr/bin/sh") << QStringLiteral("-c")
        << QStringLiteral("ulimit -u \"$1\" && /usr/bin/soffice -env:UserInstallation=file:///tmp/profile --headless --norestore --nolockcheck --nodefault"
                          " --nofirststartwizard \"--infilter=$2\" --convert-to \"$3\" --outdir /tmp/pages \"$4\" >/dev/null 2>&1 && exec cat /tmp/pages/document.pdf")
        << QStringLiteral("office") << number(kProcesses) << format.reader
        << QStringLiteral("pdf:%1:{\"PageRange\":{\"type\":\"string\",\"value\":\"1-%2\"}}").arg(format.filter).arg(kMaxPages) << document;
    return out;
}

QByteArray settings()
{
    // Names and types read in LibreOffice 26.8's share/registry/main.xcd (org.openoffice.Office.Common/Security).
    QByteArray out = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
                     "<oor:items xmlns:oor=\"http://openoffice.org/2001/registry\" xmlns:xs=\"http://www.w3.org/2001/XMLSchema\" "
                     "xmlns:xsi=\"http://www.w3.org/2001/XMLSchema-instance\">\n";
    const auto set = [&out](const char *path, const char *name, const char *value) {
        out += QByteArray("<item oor:path=\"/org.openoffice.") + path + "\"><prop oor:name=\"" + name + "\" oor:op=\"fuse\"><value>" + value + "</value></prop></item>\n";
    };
    constexpr const char *kScripting = "Office.Common/Security/Scripting";
    set(kScripting, "DisableMacrosExecution", "true");
    set(kScripting, "MacroSecurityLevel", "3");
    set(kScripting, "DisablePythonRuntime", "true");
    set(kScripting, "DisableOLEAutomation", "true");
    set(kScripting, "DisableActiveContent", "true");
    set(kScripting, "BlockUntrustedRefererLinks", "true");
    // 1: never (0 always, 2 asks, which nobody would answer).
    set("Office.Writer/Content/Update", "Link", "1");
    set("Office.Calc/Content/Update", "Link", "1");
    return out + "</oor:items>\n";
}

} // namespace preview::office
