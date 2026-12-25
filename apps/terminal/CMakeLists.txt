cmake_minimum_required(VERSION 3.21)
include(${CMAKE_CURRENT_SOURCE_DIR}/../../cmake/GrassfieldVersion.cmake) # VERSION at the repository root
project(grassfield-terminal VERSION ${GF_VERSION_NUMERIC} LANGUAGES CXX)
add_compile_definitions(GRASSFIELD_VERSION="${GF_VERSION}")

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

# Grassfield Terminal (ADR-0078): the engine is Ghostty's library, libghostty-vt, from the system's package; the windows, the
# drawing and the pseudo-terminals are ours. Packaged in grassfield-desktop like Memos.
find_package(Qt6 REQUIRED COMPONENTS Core Gui Qml Quick DBus)
# Qt 6.10+ defines the private module targets (windowchrome.h, the key mapper, QRhi, a Quick item for screen readers) only when
# asked for.
find_package(Qt6 REQUIRED COMPONENTS GuiPrivate QuickPrivate)
find_package(PkgConfig REQUIRED)
pkg_check_modules(GHOSTTY_VT REQUIRED IMPORTED_TARGET libghostty-vt>=1.0)
pkg_check_modules(WAYLAND_CLIENT REQUIRED IMPORTED_TARGET wayland-client)

# Everything but the windows: shared by the app and its tests.
add_library(grassfield-terminal-core STATIC
    src/boxdrawing.cpp src/boxdrawing.h
    src/glyphs.cpp src/glyphs.h
    src/gridbuilder.cpp src/gridbuilder.h
    src/gridnode.cpp src/gridnode.h
    src/input.cpp src/input.h
    src/launchoptions.cpp src/launchoptions.h
    src/links.cpp src/links.h
    src/pty.cpp src/pty.h
    src/session.cpp src/session.h
    src/shellcommand.cpp src/shellcommand.h
    src/shellscope.cpp src/shellscope.h
    src/terminalaccessible.cpp src/terminalaccessible.h
    src/terminalview.cpp src/terminalview.h
    src/themefile.cpp src/themefile.h)
target_include_directories(grassfield-terminal-core PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/src ${CMAKE_CURRENT_SOURCE_DIR}/..)
target_link_libraries(grassfield-terminal-core PUBLIC Qt6::Core Qt6::Gui Qt6::GuiPrivate Qt6::Quick Qt6::QuickPrivate Qt6::DBus PkgConfig::GHOSTTY_VT)

# Unit tests (gtest), also run by scripts/dev/test.sh through build-direct.sh --tests.
find_package(GTest)
if(GTest_FOUND)
    enable_testing()
    add_executable(terminal-unit-tests
        ../../tests/unit/terminal/tst_draw.cpp
        ../../tests/unit/terminal/tst_input.cpp
        ../../tests/unit/terminal/tst_launch.cpp
        ../../tests/unit/terminal/tst_main.cpp
        ../../tests/unit/terminal/tst_pty.cpp
        ../../tests/unit/terminal/tst_session.cpp
        ../../tests/unit/terminal/tst_shell.cpp
        ../../tests/unit/terminal/tst_view.cpp
        shaders/terminal.qrc)
    set_target_properties(terminal-unit-tests PROPERTIES AUTORCC ON)
    target_link_libraries(terminal-unit-tests PRIVATE grassfield-terminal-core GTest::gtest)
    add_test(NAME terminal-unit-tests COMMAND terminal-unit-tests)
endif()
