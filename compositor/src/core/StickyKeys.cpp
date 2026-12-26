#include "StickyKeys.hpp"

#include <array>

namespace gf::sticky {

    namespace {
        struct Name {
            uint32_t         mask;
            std::string_view name;
        };
        // xkb's real modifiers as every keymap of xkeyboard-config maps them (Mod4 is Super, Mod5 the AltGr level).
        constexpr std::array<Name, 5> kNames{{{0x04, "ctrl"}, {0x08, "alt"}, {0x01, "shift"}, {0x40, "super"}, {0x80, "altgr"}}};

        uint32_t                      known() {
            uint32_t mask = 0;
            for (const auto& n : kNames)
                mask |= n.mask;
            return mask;
        }

        std::string names(uint32_t mods) {
            std::string out;
            for (const auto& n : kNames) {
                if ((mods & n.mask) == 0)
                    continue;
                out += out.empty() ? "\"" : ",\"";
                out += n.name;
                out += '"';
            }
            return out;
        }
    } // namespace

    bool chosen(std::string_view options) {
        while (!options.empty()) {
            const auto comma = options.find(',');
            auto       one   = options.substr(0, comma);
            while (!one.empty() && one.front() == ' ')
                one.remove_prefix(1);
            while (!one.empty() && one.back() == ' ')
                one.remove_suffix(1);
            if (one == kOption)
                return true;
            if (comma == std::string_view::npos)
                return false;
            options.remove_prefix(comma + 1);
        }
        return false;
    }

    Held held(uint32_t latched, uint32_t locked) {
        const uint32_t locks = locked & known();
        return {.latched = latched & known() & ~locks, .locked = locks};
    }

    std::string heldJson(const Held& held) {
        std::string out = R"({"v":"gfc/1","type":"keys-held","latched":[)";
        out += names(held.latched);
        out += R"(],"locked":[)";
        out += names(held.locked);
        out += "]}";
        return out;
    }

} // namespace gf::sticky
