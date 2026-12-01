# legato — cross-platform build (Linux, Windows, macOS).
#
# The Linux desktop build can still use qmake via ./bin/build; this CMake file
# is the portable path and is what the Windows CI uses. Both compile the same
# sources and the same Qt resource bundle.

cmake_minimum_required(VERSION 3.21)
project(legato VERSION 0.1.0 LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_AUTOMOC ON)
set(CMAKE_AUTORCC ON)

if(NOT CMAKE_BUILD_TYPE AND NOT CMAKE_CONFIGURATION_TYPES)
    set(CMAKE_BUILD_TYPE Release CACHE STRING "" FORCE)
endif()

find_package(Qt6 6.4 REQUIRED COMPONENTS Core Gui Qml Quick QuickControls2 Sql)
qt_standard_project_setup()

qt_add_executable(legato
    src/main.cpp
    src/backend.cpp
    src/coach.cpp
    src/curriculum.cpp
    src/diagnostics.cpp
    src/metrics.cpp
    src/statsstore.cpp
    src/theme.cpp
    src/trainer.cpp
    src/translator.cpp
    src/typingengine.cpp
    src/typingview.cpp
    src/wordlist.cpp
    src/resources.qrc
)

target_include_directories(legato PRIVATE src)
target_link_libraries(legato PRIVATE
    Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::QuickControls2 Qt6::Sql)

# A GUI app on Windows (no console window) and a bundle on macOS.
set_target_properties(legato PROPERTIES
    WIN32_EXECUTABLE ON
    MACOSX_BUNDLE ON)

install(TARGETS legato
    BUNDLE  DESTINATION .
    RUNTIME DESTINATION bin)
