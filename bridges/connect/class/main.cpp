// grassfield-connect-class: what kind of device this computer's Bluetooth says that it is (ADR-0093 lot C7, packaging/connect/
// org.grassfield.connect.policy). SECURITY REVIEW REQUIRED (R12): it runs as root, started only by grassfield-connect-class.service, as
//   pkexec /usr/lib/grassfield/grassfield-connect-class hands-free   hands-free equipment, as in a car: the only kind to which an iPhone
//                                                                    gives its messages
//   pkexec /usr/lib/grassfield/grassfield-connect-class computer     what it was before
// Nothing comes from the caller but that word. It changes the class of each adapter and nothing else, and remembers the one it was in a
// file of /run, which the next start of the computer empties; bluetoothd puts the computer's own class back whenever it starts.
// Exit: 0 done; 1 an adapter refused, or there is no Bluetooth in this kernel; 2 usage.
#include "Management.h"

#include <algorithm>
#include <cerrno>
#include <chrono>
#include <cstdio>
#include <cstring>
#include <fcntl.h>
#include <map>
#include <poll.h>
#include <string>
#include <sys/socket.h>
#include <sys/stat.h>
#include <unistd.h>

using namespace gf::connect::management;

namespace {
    constexpr const char* kMemory = "/run/grassfield-connect-class";
    constexpr auto        kWait   = std::chrono::seconds(3);

    // <bluetooth/bluetooth.h> and <bluetooth/hci.h>, which nothing else here needs.
    constexpr int kProtocol = 1, kControl = 3;
    struct Address {
        sa_family_t    family  = AF_BLUETOOTH;
        unsigned short device  = kNoIndex;
        unsigned short channel = kControl;
    };

    int say(int status, const std::string& what) {
        std::fprintf(stderr, "grassfield-connect-class: %s\n", what.c_str());
        return status;
    }

    std::optional<Answer> ask(int socket, std::uint16_t code, std::uint16_t index, const Bytes& arguments = {}) {
        const Bytes bytes = command(code, index, arguments);
        if (::write(socket, bytes.data(), bytes.size()) != ssize_t(bytes.size()))
            return {};
        const auto until = std::chrono::steady_clock::now() + kWait;
        while (true) {
            const auto left = std::chrono::duration_cast<std::chrono::milliseconds>(until - std::chrono::steady_clock::now()).count();
            pollfd     ready{socket, POLLIN, 0};
            if (left <= 0 || ::poll(&ready, 1, int(left)) <= 0)
                return {};
            Bytes         packet(2048);
            const ssize_t got = ::read(socket, packet.data(), packet.size());
            if (got <= 0)
                return {};
            packet.resize(std::size_t(got));
            if (auto answer = answerTo(code, index, packet))
                return answer;
        }
    }

    // "0 1 12": the adapter, and what it was. Only root writes in /run.
    std::map<std::uint16_t, Kind> remembered() {
        std::map<std::uint16_t, Kind> out;
        const int                     fd = ::open(kMemory, O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
        if (fd < 0)
            return out;
        if (std::FILE* file = ::fdopen(fd, "r")) {
            unsigned index = 0, major = 0, minor = 0;
            while (out.size() < kMaxAdapters && std::fscanf(file, "%5u %3u %3u", &index, &major, &minor) == 3) {
                if (index < kNoIndex && major < 32 && minor < 256 && minor % 4 == 0)
                    out[std::uint16_t(index)] = Kind{std::uint8_t(major), std::uint8_t(minor)};
            }
            std::fclose(file);
        } else {
            ::close(fd);
        }
        return out;
    }

    bool remember(const std::map<std::uint16_t, Kind>& kinds) {
        std::string text;
        for (const auto& [index, kind] : kinds)
            text += std::to_string(index) + ' ' + std::to_string(kind.major) + ' ' + std::to_string(kind.minor) + '\n';
        const int  fd   = ::open(kMemory, O_WRONLY | O_CREAT | O_TRUNC | O_NOFOLLOW | O_CLOEXEC, S_IRUSR | S_IWUSR);
        const bool done = fd >= 0 && ::write(fd, text.data(), text.size()) == ssize_t(text.size());
        return fd >= 0 && ::close(fd) == 0 && done;
    }
}

int main(int argc, char** argv) {
    const std::string word = argc == 2 ? argv[1] : "";
    if (word != "hands-free" && word != "computer")
        return say(2, "usage: grassfield-connect-class hands-free|computer");
    if (::geteuid() != 0)
        return say(2, "must run as root");
    const int     socket = ::socket(AF_BLUETOOTH, SOCK_RAW | SOCK_CLOEXEC, kProtocol);
    const Address address;
    if (socket < 0 || ::bind(socket, reinterpret_cast<const sockaddr*>(&address), sizeof(address)) != 0)
        return say(1, std::string("no Bluetooth management here: ") + std::strerror(errno));
    const auto list = ask(socket, kReadIndexes, kNoIndex);
    if (!list || list->status != 0)
        return say(1, "the kernel does not say its adapters");

    const bool handsFree = word == "hands-free";
    const auto known     = remembered();
    auto       before    = known; // what is still to put back at the end
    bool       good      = true;
    // One that is gone took its class with it.
    const auto here = indexesIn(list->values);
    std::erase_if(before, [&](const auto& one) { return std::find(here.begin(), here.end(), one.first) == here.end(); });
    for (const std::uint16_t index : here) {
        const auto info = ask(socket, kReadInfo, index);
        const auto now  = info && info->status == 0 ? kindIn(info->values) : std::nullopt;
        // An adapter that is off says no kind, and takes one for when it is on again: what this program changed is put back then too.
        const bool off = now && saysNothing(info->values);
        if (handsFree) {
            if (!now || off || *now == kHandsFree)
                continue;
            before[index] = *now;
            // Written before it is needed: a class that cannot be put back is not changed.
            if (!remember(before))
                return say(1, std::string("cannot write ") + kMemory);
        } else if (!before.contains(index)) {
            continue; // it says so itself
        } else if (now && !off && *now != kHandsFree) {
            before.erase(index); // it has another one since
            continue;
        }
        const Kind next = handsFree ? kHandsFree : before[index];
        const auto set  = ask(socket, kSetClass, index, {next.major, next.minor});
        if (!set || set->status != 0) {
            good = false;
            say(1, "hci" + std::to_string(index) + " does not take another class");
        } else if (!handsFree) {
            before.erase(index);
        }
    }
    if (!handsFree && before.empty())
        ::unlink(kMemory);
    else if (!handsFree && before != known)
        remember(before);
    return good ? 0 : 1;
}
