cmake_minimum_required(VERSION 3.21)
include(${CMAKE_CURRENT_SOURCE_DIR}/../../cmake/GrassfieldVersion.cmake) # VERSION at the repository root
project(grassfield-preview VERSION ${GF_VERSION_NUMERIC} LANGUAGES CXX)
add_compile_definitions(GRASSFIELD_VERSION="${GF_VERSION}")

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Qml Quick DBus)
# Qt 6.10+ defines the private module targets (Qt6::GuiPrivate, linked below for windowchrome.h) only when asked for.
find_package(Qt6 REQUIRED COMPONENTS GuiPrivate)
# QtPdf/QtPdfQuick (qt6-webengine) and QtMultimedia are QML modules used at run time.
find_package(Qt6 COMPONENTS PdfQuick Multimedia)
# grassfield-pdf-facts is built on QtPdf itself.
find_package(Qt6 REQUIRED COMPONENTS Pdf)

# The application that opens an item by default, as Files asks for it (ADR-0083).
find_package(KF6Service REQUIRED)

# Shared with Grassfield Files (Qt Core only): the sort order of a folder, what opening an item may do, what an archive is, a folder's
# own look.
set(FILES_LOGIC ../files/src/filelogic.cpp ../files/src/launchguard.cpp ../files/src/archivelogic.cpp ../files/src/folderstylelogic.cpp
                ../files/src/folderstylestore.cpp ../files/src/taglogic.cpp ../files/src/tagstore.cpp)

add_executable(grassfield-preview
    src/main.cpp
    src/previewapp.cpp src/previewapp.h
    src/previewlogic.cpp src/previewlogic.h
    src/itemcard.cpp src/itemcard.h
    src/glanceinput.cpp src/glanceinput.h
    src/officesandbox.cpp src/officesandbox.h ../confine.cpp ../confine.h
    src/officepreview.cpp src/officepreview.h
    src/archivecontents.cpp src/archivecontents.h
    ${FILES_LOGIC})
target_include_directories(grassfield-preview PRIVATE ${CMAKE_CURRENT_SOURCE_DIR}/../../ui/i18n ${CMAKE_CURRENT_SOURCE_DIR}/.. ${CMAKE_CURRENT_SOURCE_DIR}/../files/src)
# windowchrome.h (ADR-0015): one Qt private header and the three xdg-toplevel-tag requests on libwayland-client.
find_package(PkgConfig REQUIRED)
pkg_check_modules(WAYLAND_CLIENT REQUIRED IMPORTED_TARGET wayland-client)
target_link_libraries(grassfield-preview PRIVATE Qt6::GuiPrivate PkgConfig::WAYLAND_CLIENT)
target_link_libraries(grassfield-preview PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::DBus KF6::Service)
target_compile_definitions(grassfield-preview PRIVATE
    GRASSFIELD_PREVIEW_QML_DIR="${CMAKE_INSTALL_PREFIX}/share/grassfield/preview/qml")

# What a PDF says of itself, for Files (ADR-0087).
add_executable(grassfield-pdf-facts src/pdffacts_main.cpp)
target_link_libraries(grassfield-pdf-facts PRIVATE Qt6::Core Qt6::Pdf)

install(TARGETS grassfield-preview RUNTIME DESTINATION bin)
install(TARGETS grassfield-pdf-facts RUNTIME DESTINATION lib/grassfield)
install(DIRECTORY qml/ DESTINATION share/grassfield/preview/qml FILES_MATCHING PATTERN "*.qml" PATTERN "*.js" PATTERN "*.svg")
install(FILES org.grassfield.Preview.desktop DESTINATION share/applications)
install(FILES ${CMAKE_CURRENT_SOURCE_DIR}/../../branding/icons/apps/org.grassfield.Preview.svg DESTINATION share/icons/hicolor/scalable/apps)

# Unit tests of the pure logic (gtest), also run by scripts/dev/test.sh through build-direct.sh --tests.
find_package(GTest)
if(GTest_FOUND)
    enable_testing()
    # tst_previewapp: the backend's worker-thread inspections, snippets and recognitions (offscreen QGuiApplication).
    add_executable(preview-unit-tests ../../tests/unit/preview/tst_previewlogic.cpp ../../tests/unit/preview/tst_shortcutstyle.cpp
                   ../../tests/unit/preview/tst_previewapp.cpp ../../tests/unit/preview/tst_itemcard.cpp ../../tests/unit/preview/tst_glanceinput.cpp ../../tests/unit/preview/tst_officepreview.cpp ../../tests/unit/preview/tst_archivecontents.cpp src/previewlogic.cpp src/previewapp.cpp
                   src/previewapp.h src/itemcard.cpp src/glanceinput.cpp src/glanceinput.h
                   src/officesandbox.cpp ../confine.cpp src/officepreview.cpp src/officepreview.h src/archivecontents.cpp src/archivecontents.h ${FILES_LOGIC})
    target_include_directories(preview-unit-tests PRIVATE src ../files/src ..)
    target_link_libraries(preview-unit-tests PRIVATE Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::DBus KF6::Service GTest::gtest GTest::gtest_main)
    add_test(NAME preview-unit-tests COMMAND preview-unit-tests)
endif()
