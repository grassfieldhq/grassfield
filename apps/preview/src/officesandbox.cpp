#include "officesandbox.h"

#include <QHash>
#include <QRegularExpression>

#include <cerrno>
#include <cstddef>
#include <fcntl.h>
#include <linux/audit.h>
#include <linux/filter.h>
#include <linux/seccomp.h>
#include <sched.h>
#include <sys/ioctl.h>
#include <sys/prctl.h>
#include <sys/resource.h>
#include <sys/socket.h>
#include <sys/syscall.h>
#include <unistd.h>

#include <csignal>
#include <vector>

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
    out << QStringLiteral("/usr/bin/bwrap");
    // Each namespace by its name: --unshare-all would go on without the user's or the network's where the kernel refuses them.
    for (const char *space : {"user", "ipc", "pid", "net", "uts", "cgroup"})
        out << QStringLiteral("--unshare-") + QLatin1String(space);
    out << QStringLiteral("--disable-userns") << QStringLiteral("--die-with-parent") << QStringLiteral("--new-session") << QStringLiteral("--cap-drop") << QStringLiteral("ALL");
    out << QStringLiteral("--seccomp") << number(fds.calls);
    out << QStringLiteral("--clearenv");
    const auto variable = [&out](const char *name, const QString &value) { out << QStringLiteral("--setenv") << QLatin1String(name) << value; };
    variable("PATH", QStringLiteral("/usr/bin"));
    variable("HOME", QStringLiteral("/tmp/home"));
    variable("SAL_USE_VCLPLUGIN", QStringLiteral("svp")); // it draws in memory: no display to look for
    static const QRegularExpression locale(QStringLiteral("\\A[A-Za-z]{1,8}(_[A-Za-z]{2})?(\\.[A-Za-z0-9-]{1,16})?(@[A-Za-z]{1,16})?\\z"));
    variable("LANG", locale.match(language).hasMatch() ? language : QStringLiteral("C.UTF-8"));
    // What it sees, all of it read only.
    const auto shown = [&out](const char *how, const QString &path) { out << QLatin1String(how) << path << path; };
    shown("--ro-bind", QStringLiteral("/usr"));
    for (const char *link : {"/lib", "/lib64"})
        out << QStringLiteral("--symlink") << QStringLiteral("usr/lib") << QLatin1String(link);
    out << QStringLiteral("--symlink") << QStringLiteral("usr/bin") << QStringLiteral("/bin");
    for (const char *path : {"/etc/fonts", "/etc/libreoffice", "/etc/ld.so.cache", "/var/cache/fontconfig"})
        shown("--ro-bind-try", QLatin1String(path));
    out << QStringLiteral("--proc") << QStringLiteral("/proc") << QStringLiteral("--dev") << QStringLiteral("/dev");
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

QByteArray refusedCalls()
{
#if defined(__x86_64__)
    constexpr uint32_t arch = AUDIT_ARCH_X86_64;
#elif defined(__aarch64__) && __BYTE_ORDER__ == __ORDER_LITTLE_ENDIAN__
    constexpr uint32_t arch = AUDIT_ARCH_AARCH64;
#else
    constexpr uint32_t arch = 0;
#endif
    if (arch == 0)
        return {};
    constexpr uint32_t kRefuse = SECCOMP_RET_ERRNO | EPERM;
    constexpr uint32_t kUnknown = SECCOMP_RET_ERRNO | ENOSYS; // as a kernel without it: the C library takes the older call
    std::vector<sock_filter> f;
    const auto add = [&f](sock_filter s) { f.push_back(s); };
    const auto loadNumber = [&add] { add(BPF_STMT(BPF_LD | BPF_W | BPF_ABS, uint32_t(offsetof(struct seccomp_data, nr)))); };
    const auto loadArgument = [&add](int index) { add(BPF_STMT(BPF_LD | BPF_W | BPF_ABS, uint32_t(offsetof(struct seccomp_data, args) + 8 * index))); };
    add(BPF_STMT(BPF_LD | BPF_W | BPF_ABS, uint32_t(offsetof(struct seccomp_data, arch))));
    add(BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, arch, 1, 0));
    add(BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_KILL_PROCESS)); // the 32-bit calls, which these numbers do not name
    loadNumber();
#if defined(__x86_64__)
    add(BPF_JUMP(BPF_JMP | BPF_JGE | BPF_K, 0x40000000u, 0, 1)); // x32: the same calls under other numbers
    add(BPF_STMT(BPF_RET | BPF_K, kRefuse));
#endif
    const auto answer = [&add](long number, uint32_t with) {
        add(BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, uint32_t(number), 0, 1));
        add(BPF_STMT(BPF_RET | BPF_K, with));
    };
    for (const long number : {
             // Another process's memory and calls.
             long(SYS_ptrace), long(SYS_process_vm_readv), long(SYS_process_vm_writev), long(SYS_kcmp), long(SYS_pidfd_getfd), long(SYS_process_madvise),
             // Keys kept by the kernel.
             long(SYS_add_key), long(SYS_request_key), long(SYS_keyctl),
             // Namespaces, mounts and roots.
             long(SYS_unshare), long(SYS_setns), long(SYS_mount), long(SYS_umount2), long(SYS_pivot_root), long(SYS_chroot), long(SYS_open_tree),
             long(SYS_move_mount), long(SYS_fsopen), long(SYS_fsconfig), long(SYS_fsmount), long(SYS_fspick), long(SYS_mount_setattr),
             long(SYS_name_to_handle_at), long(SYS_open_by_handle_at),
             // Large parts of the kernel a document has no use for.
             long(SYS_bpf), long(SYS_perf_event_open), long(SYS_userfaultfd), long(SYS_io_uring_setup), long(SYS_io_uring_enter), long(SYS_io_uring_register),
             long(SYS_fanotify_init), long(SYS_move_pages), long(SYS_migrate_pages), long(SYS_mbind), long(SYS_set_mempolicy), long(SYS_personality),
#if defined(__x86_64__)
             long(SYS_modify_ldt), long(SYS_iopl), long(SYS_ioperm),
#endif
             // The machine's.
             long(SYS_init_module), long(SYS_finit_module), long(SYS_delete_module), long(SYS_kexec_load), long(SYS_kexec_file_load), long(SYS_reboot),
             long(SYS_swapon), long(SYS_swapoff), long(SYS_acct), long(SYS_quotactl), long(SYS_syslog), long(SYS_settimeofday), long(SYS_clock_settime),
             long(SYS_adjtimex), long(SYS_clock_adjtime), long(SYS_sethostname), long(SYS_setdomainname), long(SYS_vhangup)})
        answer(number, kRefuse);
    // clone3 has its flags in memory, out of a filter's reach: the C library then calls clone.
    answer(SYS_clone3, kUnknown);
    // clone: no new namespace.
    add(BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, uint32_t(SYS_clone), 0, 4));
    loadArgument(0);
    add(BPF_JUMP(BPF_JMP | BPF_JSET | BPF_K, uint32_t(CLONE_NEWUSER | CLONE_NEWNS | CLONE_NEWPID | CLONE_NEWNET | CLONE_NEWIPC | CLONE_NEWUTS | CLONE_NEWCGROUP), 0, 1));
    add(BPF_STMT(BPF_RET | BPF_K, kRefuse));
    add(BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ALLOW));
    // socket and socketpair: a local one only.
    for (const long number : {long(SYS_socket), long(SYS_socketpair)}) {
        add(BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, uint32_t(number), 0, 4));
        loadArgument(0);
        add(BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, uint32_t(AF_UNIX), 1, 0));
        add(BPF_STMT(BPF_RET | BPF_K, kRefuse));
        add(BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ALLOW));
    }
    // ioctl: nothing typed into a terminal (TIOCSTI) nor pasted into a console (TIOCLINUX).
    add(BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, uint32_t(SYS_ioctl), 0, 5));
    loadArgument(1);
    add(BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, uint32_t(TIOCSTI), 1, 0));
    add(BPF_JUMP(BPF_JMP | BPF_JEQ | BPF_K, uint32_t(TIOCLINUX), 0, 1));
    add(BPF_STMT(BPF_RET | BPF_K, kRefuse));
    add(BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ALLOW));
    add(BPF_STMT(BPF_RET | BPF_K, SECCOMP_RET_ALLOW));
    return QByteArray(reinterpret_cast<const char *>(f.data()), qsizetype(f.size() * sizeof(sock_filter)));
}

void confineCaller(const Descriptors &fds)
{
    const struct rlimit data = {kProcessDataBytes, kProcessDataBytes};
    const struct rlimit cpu = {kProcessCpuSeconds, kProcessCpuSeconds};
    const struct rlimit core = {0, 0};
    // One of them missing is a document read without a bound: nothing starts.
    if (::prctl(PR_SET_PDEATHSIG, SIGKILL) != 0 // systemd-run becomes bubblewrap, whose own --die-with-parent holds from there
        || ::setrlimit(RLIMIT_DATA, &data) != 0 || ::setrlimit(RLIMIT_CPU, &cpu) != 0 || ::setrlimit(RLIMIT_CORE, &core) != 0
        // Every descriptor of Preview's goes when the program starts, but those meant for it.
        || ::syscall(SYS_close_range, 3u, ~0u, 4u /* CLOSE_RANGE_CLOEXEC */) != 0)
        ::_exit(126);
    for (const int fd : {fds.document, fds.settings, fds.calls}) {
        if (fd >= 0)
            ::fcntl(fd, F_SETFD, 0);
    }
    // When memory runs out, this goes first.
    const int score = ::open("/proc/self/oom_score_adj", O_WRONLY | O_CLOEXEC);
    if (score >= 0) {
        [[maybe_unused]] const ssize_t written = ::write(score, "1000", 4);
        ::close(score);
    }
}

} // namespace preview::office
