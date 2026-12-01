#pragma once

// One plugin instance per Hyprland (audit 2026-11-30, G5). Hyprland 0.56.2 refuses to load one path twice
// (CPluginSystem::loadPluginInternal, getPluginByPath), but two copies at two paths (the packaged build and the user's rebuild,
// a dev build loaded by hand) are two libraries with their own state: both would hook every event, draw two titlebars per
// window, serve the Wayland globals twice and fight over hl.plugin.grassfield.*. PLUGIN_INIT asks Hyprland's plugin list
// first and refuses a second active instance before anything is hooked. Pure (unit-tested in tests/InstancesTest.cpp); the
// glue (main.cpp) reads CPlugin entries and asks each library's exported grassfield_compositor_active().

#include <cstddef>
#include <optional>
#include <span>
#include <string_view>

namespace gf::instances {

    // The exported C function each instance answers with 1 when it is active (its hooks registered), else 0.
    inline constexpr const char* kActiveSymbol = "grassfield_compositor_active";

    // What PLUGIN_INIT appends to the description of an instance that refused itself ("[inactive: <why>]"): an older build that
    // cannot answer kActiveSymbol is judged by it.
    inline constexpr std::string_view kInactiveMark = "[inactive";

    // A plugin as Hyprland lists it (CPlugin), and its own answer.
    struct SLoaded {
        std::string_view    name;          // CPlugin::m_name (set once its PLUGIN_INIT returned; empty for the one loading now)
        std::string_view    description;   // CPlugin::m_description
        bool                self = false;  // this library (its handle is the one PLUGIN_INIT got)
        std::optional<bool> active;        // its kActiveSymbol answer; nullopt: it exports none (a build before this check)
    };

    // The index of another instance of `pluginName` that is active, or nullopt (then this one may start). An instance that
    // answers inactive, or that cannot answer and carries kInactiveMark in its description, does not count; nor does any
    // plugin of another name, nor this library.
    std::optional<size_t> otherActive(std::span<const SLoaded> loaded, std::string_view pluginName);

} // namespace gf::instances
