#include "Instances.hpp"

namespace gf::instances {

    std::optional<size_t> otherActive(std::span<const SLoaded> loaded, std::string_view pluginName) {
        for (size_t i = 0; i < loaded.size(); ++i) {
            const auto& p = loaded[i];
            if (p.self || p.name != pluginName)
                continue;
            const bool active = p.active.value_or(!p.description.contains(kInactiveMark));
            if (active)
                return i;
        }
        return std::nullopt;
    }

} // namespace gf::instances
