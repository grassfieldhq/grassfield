#pragma once

// The kernel's Bluetooth management socket, as far as grassfield-connect-class needs it (BlueZ's doc/mgmt-protocol.rst): a
// command and its answer, without any socket. Every number is little endian.

#include <cstddef>
#include <cstdint>
#include <optional>
#include <vector>

namespace gf::connect::management {

    using Bytes = std::vector<std::uint8_t>;

    inline constexpr std::uint16_t kReadIndexes = 0x0003;
    inline constexpr std::uint16_t kReadInfo    = 0x0004;
    inline constexpr std::uint16_t kSetClass    = 0x000e;
    inline constexpr std::uint16_t kNoIndex     = 0xffff;
    inline constexpr std::size_t   kHead        = 6;
    inline constexpr std::size_t   kMaxAdapters = 16;

    // The kind of device an adapter says that this computer is: its major class, and the minor one with its two low bits at 0.
    struct Kind {
        std::uint8_t major = 0;
        std::uint8_t minor = 0;

        bool operator==(const Kind&) const = default;
    };
    // Audio and video, hands-free equipment.
    inline constexpr Kind kHandsFree{0x04, 0x08};

    inline std::uint16_t number(const Bytes& bytes, std::size_t at) { return std::uint16_t(bytes[at] | bytes[at + 1] << 8); }

    inline Bytes command(std::uint16_t code, std::uint16_t index, const Bytes& arguments = {}) {
        Bytes out;
        for (const std::uint16_t value : {code, index, std::uint16_t(arguments.size())}) {
            out.push_back(std::uint8_t(value & 0xff));
            out.push_back(std::uint8_t(value >> 8));
        }
        out.insert(out.end(), arguments.begin(), arguments.end());
        return out;
    }

    struct Answer {
        std::uint8_t status = 0; // 0: done
        Bytes        values;
    };
    // The answer to that command, nothing for any other packet: the socket also tells what happens to every adapter.
    inline std::optional<Answer> answerTo(std::uint16_t code, std::uint16_t index, const Bytes& packet) {
        constexpr std::uint16_t complete = 0x0001, status = 0x0002;
        if (packet.size() < kHead + 3 || packet.size() != kHead + number(packet, 4) || number(packet, 2) != index || number(packet, kHead) != code)
            return {};
        if (number(packet, 0) == complete)
            return Answer{packet[kHead + 2], Bytes(packet.begin() + kHead + 3, packet.end())};
        if (number(packet, 0) == status)
            return Answer{packet[kHead + 2], {}};
        return {};
    }

    inline std::vector<std::uint16_t> indexesIn(const Bytes& values) {
        std::vector<std::uint16_t> out;
        const std::size_t          said = values.size() < 2 ? 0 : number(values, 0);
        for (std::size_t i = 0; i < said && i < kMaxAdapters && 2 * i + 4 <= values.size(); ++i)
            out.push_back(number(values, 2 * i + 2));
        return out;
    }

    // address (6), version, maker (2), settings (4 + 4), then the class: its low byte is the minor one, its high one says the services.
    inline constexpr std::size_t kClassAt = 17;
    inline std::optional<Kind> kindIn(const Bytes& values) {
        if (values.size() < kClassAt + 3)
            return {};
        return Kind{std::uint8_t(values[kClassAt + 1] & 0x1f), std::uint8_t(values[kClassAt] & 0xfc)};
    }
    // An adapter that is off says 0 for all of it, whatever it will be once on.
    inline bool saysNothing(const Bytes& values) {
        return values.size() >= kClassAt + 3 && values[kClassAt] == 0 && values[kClassAt + 1] == 0 && values[kClassAt + 2] == 0;
    }

} // namespace gf::connect::management
