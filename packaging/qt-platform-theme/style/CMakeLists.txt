# ADR-0129: the widget style of Qt Widgets and KDE apps (the key "grassfield"), installed in Qt's styles directory. Qt's public API only, so unlike the
# platform theme next to it, it survives a minor release of Qt; Qt passes over one built for a later release than its own.
include(${CMAKE_CURRENT_SOURCE_DIR}/../../../cmake/GrassfieldVersion.cmake) # VERSION at the repository root
find_package(Qt6 REQUIRED COMPONENTS Core Gui Widgets)

qt_add_plugin(grassfield-qt-style PLUGIN_TYPE styles CLASS_NAME GrassfieldStylePlugin)
target_sources(grassfield-qt-style PRIVATE Buttons.cpp Fields.cpp FocusRing.cpp GrassfieldStyle.cpp GrassfieldStyle.hpp Inks.cpp Inks.hpp Menus.cpp Paint.cpp
    Paint.hpp Places.cpp Places.hpp QtStyleTokens.hpp Ranges.cpp StylePlugin.cpp Tabs.cpp Views.cpp)
target_link_libraries(grassfield-qt-style PRIVATE Qt6::Core Qt6::Gui Qt6::Widgets)
# Nothing of the style is seen by the application but Qt's two plugin functions.
set_target_properties(grassfield-qt-style PROPERTIES CXX_VISIBILITY_PRESET hidden VISIBILITY_INLINES_HIDDEN ON)
install(TARGETS grassfield-qt-style LIBRARY DESTINATION lib/qt6/plugins/styles)
