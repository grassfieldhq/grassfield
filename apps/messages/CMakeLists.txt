cmake_minimum_required(VERSION 3.21)
include(${CMAKE_CURRENT_SOURCE_DIR}/../../cmake/GrassfieldVersion.cmake) # VERSION at the repository root
project(grassfield-messages VERSION ${GF_VERSION_NUMERIC} LANGUAGES CXX)
add_compile_definitions(GRASSFIELD_VERSION="${GF_VERSION}")

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

# Grassfield Messages (docs/specs/messages.md; ADR-0093 lot C6): a phone's SMS; packaged in grassfield-desktop.
find_package(Qt6 REQUIRED COMPONENTS Core Gui Qml Quick DBus)
# Qt 6.10+ defines the private module targets (Qt6::GuiPrivate, linked below for windowchrome.h) only when asked for.
find_package(Qt6 REQUIRED COMPONENTS GuiPrivate)

# What the answers of grassfield-connect become, the lists and the backend: shared by the app and its tests. The settings a window
# follows are read by Screenshot's own reader.
add_library(grassfield-messages-core STATIC
    src/messagelogic.cpp src/messagelogic.h
    src/messagesapp.cpp src/messagesapp.h
    src/rowmodel.cpp src/rowmodel.h
    ../screenshot/src/appearance.cpp ../screenshot/src/appearance.h)
target_include_directories(grassfield-messages-core PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/src ${CMAKE_CURRENT_SOURCE_DIR}/..
    ${CMAKE_CURRENT_SOURCE_DIR}/../screenshot/src ${CMAKE_CURRENT_SOURCE_DIR}/../../ui/i18n)
target_link_libraries(grassfield-messages-core PUBLIC Qt6::Core Qt6::Gui Qt6::DBus)

add_executable(grassfield-messages src/main.cpp src/messagesinstance.h)
# windowchrome.h (ADR-0015): one Qt private header and the three xdg-toplevel-tag requests on libwayland-client.
find_package(PkgConfig REQUIRED)
pkg_check_modules(WAYLAND_CLIENT REQUIRED IMPORTED_TARGET wayland-client)
target_link_libraries(grassfield-messages PRIVATE grassfield-messages-core Qt6::GuiPrivate PkgConfig::WAYLAND_CLIENT
    Qt6::Gui Qt6::Qml Qt6::Quick Qt6::DBus)
target_compile_definitions(grassfield-messages PRIVATE
    GRASSFIELD_MESSAGES_QML_DIR="${CMAKE_INSTALL_PREFIX}/share/grassfield/messages/qml")

install(TARGETS grassfield-messages RUNTIME DESTINATION bin)
install(DIRECTORY qml/ DESTINATION share/grassfield/messages/qml FILES_MATCHING PATTERN "*.qml" PATTERN "*.js")
install(FILES org.grassfield.Messages.desktop DESTINATION share/applications)
install(FILES ${CMAKE_CURRENT_SOURCE_DIR}/../../branding/icons/apps/org.grassfield.Messages.svg
    DESTINATION share/icons/hicolor/scalable/apps)

# Unit tests (gtest), also run by scripts/dev/test.sh through build-direct.sh --tests.
find_package(GTest)
if(GTest_FOUND)
    enable_testing()
    add_executable(messages-unit-tests
        ../../tests/unit/messages/tst_messagelogic.cpp
        ../../tests/unit/messages/tst_messagesapp.cpp)
    target_link_libraries(messages-unit-tests PRIVATE grassfield-messages-core GTest::gtest)
    add_test(NAME messages-unit-tests COMMAND messages-unit-tests)
endif()
