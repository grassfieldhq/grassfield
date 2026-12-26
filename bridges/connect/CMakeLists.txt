cmake_minimum_required(VERSION 3.21)
include(${CMAKE_CURRENT_SOURCE_DIR}/../../cmake/GrassfieldVersion.cmake) # VERSION at the repository root
project(grassfield-connect VERSION ${GF_VERSION_NUMERIC} LANGUAGES CXX C)
add_compile_definitions(GRASSFIELD_VERSION="${GF_VERSION}")

# ADR-0093: C++/Qt 6 (QtCore + QtDBus + QtNetwork for the address type), no other dependency. KDE Connect is run, never linked.
set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Core DBus Network)

# The start-up guards and the loss of the bus are the menu bridge's (one copy of each rule).
set(BRIDGE ../menu-bridge/src)

set(CONNECT_LOGIC
    src/Policy.cpp src/Policy.h
    src/Grants.cpp src/Grants.h
    src/EngineConfig.cpp src/EngineConfig.h
    src/Device.cpp src/Device.h
    src/Engine.cpp src/Engine.h
    src/Notices.cpp src/Notices.h
    src/PhoneNotes.cpp src/PhoneNotes.h
    src/Activities.cpp src/Activities.h
    src/Timers.h
    src/Transfers.cpp src/Transfers.h
    src/Sender.cpp src/Sender.h
    src/Telephony.cpp src/Telephony.h
    src/Bluetooth.cpp src/Bluetooth.h
    src/MediaPause.cpp src/MediaPause.h
    src/Calls.cpp src/Calls.h
    src/AlertProtocol.cpp src/AlertProtocol.h
    src/AlertSession.cpp src/AlertSession.h
    src/Advertisement.cpp src/Advertisement.h
    src/PhoneAlerts.cpp src/PhoneAlerts.h
    src/TextProtocol.cpp src/TextProtocol.h
    src/TextSession.cpp src/TextSession.h
    src/Units.cpp src/Units.h
    src/PhoneTexts.cpp src/PhoneTexts.h
    src/Peer.cpp src/Peer.h
    src/Shown.cpp src/Shown.h
    src/Sessions.cpp src/Sessions.h
    src/Helper.cpp src/Helper.h
    src/SharedInput.cpp src/SharedInput.h
    src/Folders.cpp src/Folders.h
    src/People.cpp src/People.h
    src/Texts.cpp src/Texts.h
    src/ShellLink.cpp src/ShellLink.h
    src/Shell.cpp src/Shell.h
    src/Service.cpp src/Service.h
    src/Log.h
    ${BRIDGE}/Safety.cpp ${BRIDGE}/Safety.h)

add_executable(grassfield-connect src/main.cpp src/Wake.h ${BRIDGE}/BusLoss.h ${CONNECT_LOGIC})
target_include_directories(grassfield-connect PRIVATE ${BRIDGE} ../../ui/i18n)
target_link_libraries(grassfield-connect PRIVATE Qt6::Core Qt6::DBus Qt6::Network)
install(TARGETS grassfield-connect RUNTIME DESTINATION bin)

# One pointer and keyboard for several devices (lot C6): a program of its own, the only one that links libei, Wayland and xkbcommon.
find_package(PkgConfig REQUIRED)
pkg_check_modules(INPUT REQUIRED IMPORTED_TARGET libeis-1.0 wayland-client xkbcommon)
find_program(WAYLAND_SCANNER wayland-scanner REQUIRED)
set(INPUT_PROTOCOLS)
foreach(protocol virtual-keyboard-unstable-v1 wlr-virtual-pointer-unstable-v1 xdg-output-unstable-v1)
    set(xml ${CMAKE_CURRENT_SOURCE_DIR}/protocols/${protocol}.xml)
    add_custom_command(OUTPUT ${protocol}-client-protocol.h COMMAND ${WAYLAND_SCANNER} client-header ${xml} ${protocol}-client-protocol.h DEPENDS ${xml})
    add_custom_command(OUTPUT ${protocol}-protocol.c COMMAND ${WAYLAND_SCANNER} private-code ${xml} ${protocol}-protocol.c DEPENDS ${xml})
    list(APPEND INPUT_PROTOCOLS ${CMAKE_CURRENT_BINARY_DIR}/${protocol}-client-protocol.h ${CMAKE_CURRENT_BINARY_DIR}/${protocol}-protocol.c)
endforeach()
add_executable(grassfield-connect-input
    input/main.cpp
    input/Typist.cpp input/Typist.h
    input/VirtualInput.cpp input/VirtualInput.h
    input/InputServer.cpp input/InputServer.h
    input/RemoteDesktop.cpp input/RemoteDesktop.h
    input/PointerReturn.cpp input/PointerReturn.h
    ${INPUT_PROTOCOLS})
target_include_directories(grassfield-connect-input PRIVATE input src ${CMAKE_CURRENT_BINARY_DIR})
target_link_libraries(grassfield-connect-input PRIVATE Qt6::Core Qt6::DBus PkgConfig::INPUT)
install(TARGETS grassfield-connect-input RUNTIME DESTINATION lib/grassfield)

# What kind of device this computer's Bluetooth says that it is (lot C7): a root program of its own, without Qt nor any library.
add_executable(grassfield-connect-class class/main.cpp class/Management.h)
set_target_properties(grassfield-connect-class PROPERTIES AUTOMOC OFF)
install(TARGETS grassfield-connect-class RUNTIME DESTINATION lib/grassfield)

# The plugins without code by which the engine tells what another computer can do: it reads their descriptions from a folder of ours.
foreach(marker connect pointer)
    add_library(grassfield-${marker}-marker MODULE marker/${marker}.cpp marker/grassfield_${marker}.json)
    target_link_libraries(grassfield-${marker}-marker PRIVATE Qt6::Core)
    set_target_properties(grassfield-${marker}-marker PROPERTIES PREFIX "" OUTPUT_NAME grassfield_${marker})
    install(TARGETS grassfield-${marker}-marker LIBRARY DESTINATION lib/grassfield/connect/plugins/kdeconnect)
endforeach()
# What the engine forgets to tell Qt (engine/types.cpp), loaded by its start.
add_library(grassfield-connect-types MODULE engine/types.cpp)
target_link_libraries(grassfield-connect-types PRIVATE Qt6::Core Qt6::DBus)
set_target_properties(grassfield-connect-types PROPERTIES PREFIX "" OUTPUT_NAME engine-types)
install(TARGETS grassfield-connect-types LIBRARY DESTINATION lib/grassfield/connect)
install(FILES dbus/org.grassfield.Connect1.xml DESTINATION share/dbus-1/interfaces)

# Unit tests (gtest), also built by build-direct.sh --tests and run by scripts/dev/test.sh.
option(GRASSFIELD_BUILD_TESTS "Build the Connect unit tests" ON)
find_package(GTest)
if(GRASSFIELD_BUILD_TESTS AND GTest_FOUND)
    enable_testing()
    add_executable(connect-unit-tests ../../tests/unit/connect/tst_connect.cpp ../../tests/unit/connect/tst_alerts.cpp
                   ../../tests/unit/connect/tst_shared.cpp ../../tests/unit/connect/tst_iphone.cpp input/Typist.cpp ${CONNECT_LOGIC})
    target_include_directories(connect-unit-tests PRIVATE src input class ${BRIDGE})
    target_compile_definitions(connect-unit-tests PRIVATE GRASSFIELD_CONNECT_DBUS_XML="${CMAKE_CURRENT_SOURCE_DIR}/dbus/org.grassfield.Connect1.xml")
    target_link_libraries(connect-unit-tests PRIVATE Qt6::Core Qt6::DBus Qt6::Network GTest::gtest PkgConfig::INPUT)
    add_test(NAME connect-unit-tests COMMAND connect-unit-tests)
endif()
