cmake_minimum_required(VERSION 3.21)
include(${CMAKE_CURRENT_SOURCE_DIR}/../../cmake/GrassfieldVersion.cmake) # VERSION at the repository root
project(grassfield-settings VERSION ${GF_VERSION_NUMERIC} LANGUAGES CXX)
add_compile_definitions(GRASSFIELD_VERSION="${GF_VERSION}")

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Gui Qml Quick DBus)
# Qt 6.10+ defines the private module targets (Qt6::GuiPrivate, linked below for windowchrome.h) only when asked for.
find_package(Qt6 REQUIRED COMPONENTS GuiPrivate)

add_executable(grassfield-settings src/main.cpp src/backend.cpp src/backend.h src/systemguard.cpp src/systemguard.h src/systembus.cpp src/systembus.h src/accounts.cpp src/accounts.h src/ownpassword.cpp src/ownpassword.h src/busjobs.cpp src/busjobs.h src/qtbuscaller.h src/signalqueue.h src/settingsinstance.h src/iconlookup.h src/iconprovider.h src/accountpictureprovider.h src/shortcutinhibitor.h src/keylabel.h
    # Default Apps writes the session list through Files' writer (DefaultApps::writeSessionDefaults; Qt Core only).
    ../files/src/applicationslogic.cpp ../files/src/applicationslogic.h)
# windowchrome.h (ADR-0015): one Qt private header and the three xdg-toplevel-tag requests on libwayland-client.
find_package(PkgConfig REQUIRED)
pkg_check_modules(WAYLAND_CLIENT REQUIRED IMPORTED_TARGET wayland-client)
target_link_libraries(grassfield-settings PRIVATE Qt6::GuiPrivate PkgConfig::WAYLAND_CLIENT)
target_link_libraries(grassfield-settings PRIVATE Qt6::Gui Qt6::Qml Qt6::Quick Qt6::DBus)
# Users (ADR-0077): crypt(3) of libxcrypt hashes a new password before AccountsService's SetPassword, which takes it hashed.
# libpwquality is loaded at run time when it is installed (accounts.cpp), never linked.
find_library(CRYPT_LIBRARY crypt REQUIRED)
target_link_libraries(grassfield-settings PRIVATE ${CRYPT_LIBRARY})
# One's own password (ADR-0077 section 1b): forkpty(3) of glibc's libutil runs passwd(1) on a pseudo-terminal.
find_library(UTIL_LIBRARY util REQUIRED)
target_link_libraries(grassfield-settings PRIVATE ${UTIL_LIBRARY})
# The Vault's re-key in the Secret Service's encrypted session (dh-ietf1024-sha256-aes128-cbc-pkcs7): OpenSSL's libcrypto for
# the Diffie-Hellman arithmetic and AES-128-CBC (ADR-0077 section 1b).
find_package(OpenSSL REQUIRED COMPONENTS Crypto)
target_link_libraries(grassfield-settings PRIVATE OpenSSL::Crypto)
# Keyboard Shortcuts (ADR-0079 section 6): what a key types in the session's first layout (keylabel.h).
pkg_check_modules(XKBCOMMON REQUIRED IMPORTED_TARGET xkbcommon)
target_link_libraries(grassfield-settings PRIVATE PkgConfig::XKBCOMMON)
target_compile_definitions(grassfield-settings PRIVATE
    GRASSFIELD_SETTINGS_QML_DIR="${CMAKE_INSTALL_PREFIX}/share/grassfield/settings/qml")

install(TARGETS grassfield-settings RUNTIME DESTINATION bin)
install(DIRECTORY qml/ DESTINATION share/grassfield/settings/qml FILES_MATCHING PATTERN "*.qml" PATTERN "*.js")
install(FILES org.grassfield.Settings.desktop DESTINATION share/applications)
install(FILES ${CMAKE_CURRENT_SOURCE_DIR}/../../branding/icons/apps/org.grassfield.Settings.svg DESTINATION share/icons/hicolor/scalable/apps)
target_include_directories(grassfield-settings PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/../../ui/i18n ${CMAKE_CURRENT_SOURCE_DIR}/..)
