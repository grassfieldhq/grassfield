cmake_minimum_required(VERSION 3.21)
include(${CMAKE_CURRENT_SOURCE_DIR}/../../cmake/GrassfieldVersion.cmake) # VERSION at the repository root
project(grassfield-passkeys VERSION ${GF_VERSION_NUMERIC} LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
add_compile_options(-Wall -Wextra)

# Passkeys for the session's browsers (docs/specs/passkeys.md; ADR-0117); packaged in grassfield-desktop. Three programs: the broker that has the
# device (a system service), the one that has the keys (a user service, and the commands), and the window that asks.
find_package(Qt6 REQUIRED COMPONENTS Core DBus Gui Qml Quick)
# windowchrome.h (ADR-0015): one Qt private header. Qt 6.10+ defines the target only when asked for.
find_package(Qt6 REQUIRED COMPONENTS GuiPrivate)
find_package(PkgConfig REQUIRED)
pkg_check_modules(CRYPTO REQUIRED IMPORTED_TARGET libcrypto)
pkg_check_modules(SECRET REQUIRED IMPORTED_TARGET libsecret-1)
pkg_check_modules(SYSTEMD REQUIRED IMPORTED_TARGET libsystemd)
pkg_check_modules(WAYLAND_CLIENT REQUIRED IMPORTED_TARGET wayland-client)

# The rules, without Qt or a system: what the unit tests hold.
add_library(passkeys-core STATIC src/cbor.cpp src/ctaphid.cpp src/keys.cpp src/authenticator.cpp)
target_include_directories(passkeys-core PUBLIC src)
target_link_libraries(passkeys-core PUBLIC PkgConfig::CRYPTO)
add_library(passkeys-session STATIC src/shown.cpp src/vault.cpp src/person.cpp src/consent.cpp src/link.cpp src/daemon.cpp src/control.cpp
    src/person.h src/consent.h src/link.h src/daemon.h)
target_include_directories(passkeys-session PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/..)
target_link_libraries(passkeys-session PUBLIC passkeys-core Qt6::Core Qt6::DBus PkgConfig::SECRET PkgConfig::SYSTEMD)

add_executable(grassfield-passkeys src/main.cpp)
target_link_libraries(grassfield-passkeys PRIVATE passkeys-session)

add_library(passkeys-broker STATIC broker/broker.cpp)
set_target_properties(passkeys-broker PROPERTIES AUTOMOC OFF)
add_executable(grassfield-passkeys-broker broker/main.cpp)
set_target_properties(grassfield-passkeys-broker PROPERTIES AUTOMOC OFF)
target_link_libraries(grassfield-passkeys-broker PRIVATE passkeys-broker PkgConfig::SYSTEMD)

# appearance.cpp: the settings a window follows, as Grassfield Screenshot, Messages and Passwords read them.
add_executable(grassfield-passkeys-window window/main.cpp ../screenshot/src/appearance.cpp ../screenshot/src/appearance.h)
target_include_directories(grassfield-passkeys-window PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/.. ${CMAKE_CURRENT_SOURCE_DIR}/../screenshot/src
    ${CMAKE_CURRENT_SOURCE_DIR}/../../ui/i18n)
target_link_libraries(grassfield-passkeys-window PRIVATE Qt6::GuiPrivate Qt6::Qml Qt6::Quick PkgConfig::WAYLAND_CLIENT)
target_compile_definitions(grassfield-passkeys-window PRIVATE GRASSFIELD_PASSKEYS_QML_DIR="${CMAKE_INSTALL_PREFIX}/share/grassfield/passkeys/qml")

install(TARGETS grassfield-passkeys RUNTIME DESTINATION bin)
install(TARGETS grassfield-passkeys-broker grassfield-passkeys-window RUNTIME DESTINATION lib/grassfield)
install(DIRECTORY qml/ DESTINATION share/grassfield/passkeys/qml FILES_MATCHING PATTERN "*.qml")

# Unit tests (gtest), also run by scripts/dev/test.sh through build-direct.sh --tests.
find_package(GTest)
if(GTest_FOUND)
    enable_testing()
    add_executable(passkeys-unit-tests
        ../../tests/unit/passkeys/tst_cbor.cpp
        ../../tests/unit/passkeys/tst_ctaphid.cpp
        ../../tests/unit/passkeys/tst_authenticator.cpp
        ../../tests/unit/passkeys/tst_broker.cpp
        ../../tests/unit/passkeys/tst_session.cpp)
    set_target_properties(passkeys-unit-tests PROPERTIES AUTOMOC OFF)
    target_include_directories(passkeys-unit-tests PRIVATE broker)
    target_link_libraries(passkeys-unit-tests PRIVATE passkeys-session passkeys-broker GTest::gtest GTest::gtest_main)
    add_test(NAME passkeys-unit-tests COMMAND passkeys-unit-tests)
endif()
