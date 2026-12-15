cmake_minimum_required(VERSION 3.22)
project(thanossnap LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
# The factory macro hides a Q_OBJECT from moc.
list(APPEND CMAKE_AUTOMOC_MACRO_NAMES KWIN_EFFECT_FACTORY_SUPPORTED_ENABLED)

find_package(ECM REQUIRED NO_MODULE)
set(CMAKE_MODULE_PATH ${ECM_MODULE_PATH})
# Install into Qt's own plugin directory, where KWin looks.
set(QT_MAJOR_VERSION 6)
set(KDE_INSTALL_USE_QT_SYS_PATHS ON)
include(KDEInstallDirs)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Widgets)
find_package(KF6 REQUIRED COMPONENTS Config CoreAddons)
find_package(KWin REQUIRED)
find_package(epoxy REQUIRED)

add_library(thanossnap MODULE thanossnap.cpp)
qt_add_resources(thanossnap shaders PREFIX /thanossnap FILES snap.vert snap.frag)
target_link_libraries(thanossnap PRIVATE KWin::kwin KF6::ConfigCore KF6::CoreAddons Qt6::Gui epoxy::epoxy)

# Laid out like a Qt plugin dir so test.sh can point QT_PLUGIN_PATH at it.
set_target_properties(thanossnap PROPERTIES
    PREFIX ""
    LIBRARY_OUTPUT_DIRECTORY ${CMAKE_BINARY_DIR}/plugins/kwin/effects/plugins)

install(TARGETS thanossnap DESTINATION ${KDE_INSTALL_PLUGINDIR}/kwin/effects/plugins)
