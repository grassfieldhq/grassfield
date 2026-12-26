// The kernel's Bluetooth management socket as far as grassfield-connect-class sees it (tests/shell/connect_class.sh): linked into the real
// program in place of the calls that reach the kernel, since a test has neither an adapter nor root. Test only, never installed.
//   FAKE_DIR       "adapters" holds "INDEX MAJOR MINOR" a line and is written back; "memory" stands for the file of /run
//   FAKE_OFF       an adapter that is off: it says no kind (0 0), and takes one for when it is on again (doc/mgmt-protocol.rst)
//   FAKE_REFUSES   an adapter that does not take another class; FAKE_SILENT=1: nothing answers
#include <cerrno>
#include <cstdint>
#include <cstdlib>
#include <fcntl.h>
#include <fstream>
#include <map>
#include <string>
#include <sys/socket.h>
#include <sys/syscall.h>
#include <thread>
#include <unistd.h>
#include <vector>

namespace {
    using Bytes = std::vector<std::uint8_t>;

    std::string in(const char* name) { return std::string(std::getenv("FAKE_DIR")) + "/" + name; }

    void add(Bytes& bytes, unsigned value) {
        bytes.push_back(std::uint8_t(value & 0xff));
        bytes.push_back(std::uint8_t(value >> 8));
    }

    void say(int fd, unsigned event, unsigned index, const Bytes& what) {
        Bytes out;
        for (const unsigned value : {event, index, unsigned(what.size())})
            add(out, value);
        out.insert(out.end(), what.begin(), what.end());
        [[maybe_unused]] const ssize_t written = ::write(fd, out.data(), out.size());
    }

    void kernel(int fd) {
        const char *refuses = std::getenv("FAKE_REFUSES"), *off = std::getenv("FAKE_OFF");
        Bytes       asked(512);
        for (ssize_t got; (got = ::read(fd, asked.data(), asked.size())) >= 6;) {
            const unsigned code = asked[0] | asked[1] << 8, index = asked[2] | asked[3] << 8;
            if (std::getenv("FAKE_SILENT"))
                continue;
            std::map<unsigned, std::pair<unsigned, unsigned>> adapters;
            std::ifstream                                     file(in("adapters"));
            for (unsigned i = 0, major = 0, minor = 0; file >> i >> major >> minor;)
                adapters[i] = {major, minor};
            say(fd, 0x0006, 0, {1, 2, 3, 4}); // something else happens first
            Bytes answer;
            add(answer, code);
            answer.push_back(0);
            if (code == 0x0003) {
                add(answer, unsigned(adapters.size()));
                for (const auto& [i, kind] : adapters)
                    add(answer, i);
            } else if (code == 0x0004) {
                Bytes info(280);
                if (!off || index != unsigned(std::atoi(off))) {
                    info[17] = std::uint8_t(adapters[index].second);
                    info[18] = std::uint8_t(adapters[index].first);
                    info[19] = 0x6c;
                }
                answer.insert(answer.end(), info.begin(), info.end());
            } else if (refuses && index == unsigned(std::atoi(refuses))) {
                Bytes status;
                add(status, code);
                status.push_back(0x14);
                say(fd, 0x0002, index, status);
                continue;
            } else {
                adapters[index] = {asked[6], asked[7]};
                std::ofstream now(in("adapters"));
                for (const auto& [i, kind] : adapters)
                    now << i << ' ' << kind.first << ' ' << kind.second << '\n';
                answer.insert(answer.end(), {asked[7], asked[6], 0x6c});
            }
            say(fd, 0x0001, index, answer);
        }
    }
}

extern "C" {
uid_t geteuid() noexcept { return 0; }

int socket(int family, int, int protocol) noexcept {
    int ends[2];
    if (family != AF_BLUETOOTH || protocol != 1 || ::socketpair(AF_UNIX, SOCK_SEQPACKET, 0, ends) != 0) {
        errno = EAFNOSUPPORT;
        return -1;
    }
    std::thread(kernel, ends[1]).detach();
    return ends[0];
}

int bind(int, const sockaddr* address, socklen_t size) noexcept {
    const auto* words = reinterpret_cast<const unsigned short*>(address);
    return size == 6 && words[0] == AF_BLUETOOTH && words[1] == 0xffff && words[2] == 3 ? 0 : -1;
}

int open(const char* path, int flags, ...) {
    return int(::syscall(SYS_openat, AT_FDCWD, std::string(path) == "/run/grassfield-connect-class" ? in("memory").c_str() : path, flags, 0600));
}

int unlink(const char* path) noexcept { return ::unlinkat(AT_FDCWD, std::string(path) == "/run/grassfield-connect-class" ? in("memory").c_str() : path, 0); }
}
