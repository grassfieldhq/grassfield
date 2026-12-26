#include "confine.h"

#include <cerrno>
#include <csignal>
#include <cstddef>
#include <vector>

#include <fcntl.h>
#include <linux/audit.h>
#include <linux/filter.h>
#include <linux/seccomp.h>
#include <sched.h>
#include <sys/ioctl.h>
#include <sys/mman.h>
#include <sys/prctl.h>
#include <sys/resource.h>
#include <sys/socket.h>
#include <sys/syscall.h>
#include <unistd.h>

namespace grassfield::apps::confine {

QStringList bubblewrap(int calls)
{
    QStringList out{QStringLiteral("/usr/bin/bwrap")};
    // Each namespace by its name: --unshare-all would go on without the user's or the network's where the kernel refuses them.
    for (const char *space : {"user", "ipc", "pid", "net", "uts", "cgroup"})
        out << QStringLiteral("--unshare-") + QLatin1String(space);
    out << QStringLiteral("--disable-userns") << QStringLiteral("--die-with-parent") << QStringLiteral("--new-session") << QStringLiteral("--cap-drop") << QStringLiteral("ALL");
    out << QStringLiteral("--seccomp") << QString::number(calls);
    out << QStringLiteral("--clearenv") << QStringLiteral("--setenv") << QStringLiteral("PATH") << QStringLiteral("/usr/bin");
    out << QStringLiteral("--ro-bind") << QStringLiteral("/usr") << QStringLiteral("/usr");
    for (const char *link : {"/lib", "/lib64"})
        out << QStringLiteral("--symlink") << QStringLiteral("usr/lib") << QLatin1String(link);
    out << QStringLiteral("--symlink") << QStringLiteral("usr/bin") << QStringLiteral("/bin");
    out << QStringLiteral("--ro-bind-try") << QStringLiteral("/etc/ld.so.cache") << QStringLiteral("/etc/ld.so.cache");
    out << QStringLiteral("--proc") << QStringLiteral("/proc") << QStringLiteral("--dev") << QStringLiteral("/dev");
    return out;
}

int inMemory(const char *name, const QByteArray &bytes)
{
    const int fd = ::memfd_create(name, MFD_CLOEXEC);
    if (fd < 0)
        return -1;
    if (::write(fd, bytes.constData(), size_t(bytes.size())) != ssize_t(bytes.size()) || ::lseek(fd, 0, SEEK_SET) != 0) {
        ::close(fd);
        return -1;
    }
    return fd;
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

void caller(const Bounds &bounds, const std::array<int, 3> &keep)
{
    const struct rlimit data = {bounds.dataBytes, bounds.dataBytes};
    const struct rlimit cpu = {bounds.cpuSeconds, bounds.cpuSeconds};
    const struct rlimit core = {0, 0};
    // One of them missing is a file read without a bound: nothing starts.
    if (::prctl(PR_SET_PDEATHSIG, SIGKILL) != 0 // systemd-run becomes bubblewrap, whose own --die-with-parent holds from there
        || ::setrlimit(RLIMIT_DATA, &data) != 0 || ::setrlimit(RLIMIT_CPU, &cpu) != 0 || ::setrlimit(RLIMIT_CORE, &core) != 0
        // Every descriptor of the app's goes when the program starts, but those meant for it.
        || ::syscall(SYS_close_range, 3u, ~0u, 4u /* CLOSE_RANGE_CLOEXEC */) != 0)
        ::_exit(126);
    for (const int fd : keep) {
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

} // namespace grassfield::apps::confine
