cmake_minimum_required(VERSION 3.21)
include(${CMAKE_CURRENT_SOURCE_DIR}/../../cmake/GrassfieldVersion.cmake) # VERSION at the repository root
project(grassfield-connect VERSION ${GF_VERSION_NUMERIC} LANGUAGES CXX)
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
    src/Peer.cpp src/Peer.h
    src/Shown.cpp src/Shown.h
    src/Sessions.cpp src/Sessions.h
    src/ShellLink.cpp src/ShellLink.h
    src/Shell.cpp src/Shell.h
    src/Service.cpp src/Service.h
    src/Log.h
    ${BRIDGE}/Safety.cpp ${BRIDGE}/Safety.h)

add_executable(grassfield-connect src/main.cpp src/Wake.h ${BRIDGE}/BusLoss.h ${CONNECT_LOGIC})
target_include_directories(grassfield-connect PRIVATE ${BRIDGE} ../../ui/i18n)
target_link_libraries(grassfield-connect PRIVATE Qt6::Core Qt6::DBus Qt6::Network)
install(TARGETS grassfield-connect RUNTIME DESTINATION bin)

# The plugin without code by which Grassfield computers know each other: the engine reads its description from a folder of ours.
add_library(grassfield-connect-marker MODULE marker/Marker.cpp marker/grassfield_connect.json)
target_link_libraries(grassfield-connect-marker PRIVATE Qt6::Core)
set_target_properties(grassfield-connect-marker PROPERTIES PREFIX "" OUTPUT_NAME grassfield_connect)
install(TARGETS grassfield-connect-marker LIBRARY DESTINATION lib/grassfield/connect/plugins/kdeconnect)
install(FILES dbus/org.grassfield.Connect1.xml DESTINATION share/dbus-1/interfaces)

# Unit tests (gtest), also built by build-direct.sh --tests and run by scripts/dev/test.sh.
option(GRASSFIELD_BUILD_TESTS "Build the Connect unit tests" ON)
find_package(GTest)
if(GRASSFIELD_BUILD_TESTS AND GTest_FOUND)
    enable_testing()
    add_executable(connect-unit-tests ../../tests/unit/connect/tst_connect.cpp ../../tests/unit/connect/tst_alerts.cpp ${CONNECT_LOGIC})
    target_include_directories(connect-unit-tests PRIVATE src ${BRIDGE})
    target_compile_definitions(connect-unit-tests PRIVATE GRASSFIELD_CONNECT_DBUS_XML="${CMAKE_CURRENT_SOURCE_DIR}/dbus/org.grassfield.Connect1.xml")
    target_link_libraries(connect-unit-tests PRIVATE Qt6::Core Qt6::DBus Qt6::Network GTest::gtest)
    add_test(NAME connect-unit-tests COMMAND connect-unit-tests)
endif()
