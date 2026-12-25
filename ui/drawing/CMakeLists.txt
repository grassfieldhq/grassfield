cmake_minimum_required(VERSION 3.21)
include(${CMAKE_CURRENT_SOURCE_DIR}/../../cmake/GrassfieldVersion.cmake) # VERSION at the repository root
project(grassfield-drawing VERSION ${GF_VERSION_NUMERIC} LANGUAGES CXX)
add_compile_definitions(GRASSFIELD_VERSION="${GF_VERSION}")

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Qml)
qt_policy(SET QTP0001 NEW)

# The capture editor's drawing code (ADR-0079 section 5), compiled in: the shapes and their geometry, the undo stack, the tools and
# the scene model. Its document, exporter and app stay out.
set(EDITOR ${CMAKE_CURRENT_SOURCE_DIR}/../../apps/screenshot)

# As ui/i18n: the backing library is STATIC, so that the plugin is the only library to install. The qmldir is this directory's own
# (the module also holds the editor's scene, ShapeScene.qml).
qt_add_library(grassfield_drawing STATIC)
qt_add_plugin(grassfield_drawingplugin SHARED CLASS_NAME GrassfieldDrawingPlugin)
qt_add_qml_module(grassfield_drawing
    URI Grassfield.Drawing
    VERSION 1.0
    PLUGIN_TARGET grassfield_drawingplugin
    CLASS_NAME GrassfieldDrawingPlugin
    NO_GENERATE_PLUGIN_SOURCE
    NO_GENERATE_QMLDIR
    TYPEINFO plugin.qmltypes
    OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/Grassfield/Drawing
    SOURCES screendrawing.h screendrawing.cpp
        ${EDITOR}/src/annotations.h ${EDITOR}/src/annotations.cpp
        ${EDITOR}/src/layermodel.h ${EDITOR}/src/layermodel.cpp
        ${EDITOR}/src/layers.h ${EDITOR}/src/layers.cpp
        ${EDITOR}/src/toolcontroller.h ${EDITOR}/src/toolcontroller.cpp
        ${EDITOR}/src/undostack.h ${EDITOR}/src/undostack.cpp)
set_target_properties(grassfield_drawing PROPERTIES POSITION_INDEPENDENT_CODE ON)
target_include_directories(grassfield_drawing PRIVATE ${CMAKE_CURRENT_SOURCE_DIR} ${EDITOR}/src)
target_link_libraries(grassfield_drawing PRIVATE Qt6::Core Qt6::Gui Qt6::Qml)
target_sources(grassfield_drawingplugin PRIVATE plugin.cpp)
target_link_libraries(grassfield_drawingplugin PRIVATE Qt6::Core Qt6::Gui Qt6::Qml)

install(TARGETS grassfield_drawingplugin LIBRARY DESTINATION lib/qt6/qml/Grassfield/Drawing)
install(FILES qmldir ${EDITOR}/qml/ShapeScene.qml ${CMAKE_BINARY_DIR}/Grassfield/Drawing/plugin.qmltypes
    DESTINATION lib/qt6/qml/Grassfield/Drawing)
