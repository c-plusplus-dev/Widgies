cmake_minimum_required(VERSION 4.0)
if(APPLE)
    set(CMAKE_OSX_ARCHITECTURES "arm64;x86_64" CACHE STRING "Build universal binary" FORCE)
endif()
project(Widgies)

set(CMAKE_CXX_STANDARD 20)

set(RESOURCE_FILES
        assets/JetBrainsMono-Regular.ttf
        assets/Widgies.icns
        assets/SplashScreen
)

set_source_files_properties(${RESOURCE_FILES} PROPERTIES
        MACOSX_PACKAGE_LOCATION "Resources"
)

if(APPLE)
    if(EXISTS "/opt/homebrew/include")
        include_directories("/opt/homebrew/include")
    else()
        include_directories("/usr/local/include")
    endif()
endif()

add_executable(Widgies MACOSX_BUNDLE
        main.mm
        src/Render/Render.mm
        src/Render/Render.h
        ${RESOURCE_FILES}
        src/Widget/Widget.mm
        src/Widget/Widget.h
        src/Widget/WidgetProtocol.cpp
        src/Widget/WidgetProtocol.h
        src/Helpers.h
        src/Window/Window.mm
        src/Window/Window.h
        src/Splash/Splash.cpp
        src/Splash/Splash.h
)

find_package(tomlplusplus CONFIG REQUIRED)
add_subdirectory(third_party/Clipper2/CPP)

target_link_libraries(Widgies
        "-framework Cocoa"
        "-framework CoreGraphics"
        "-framework CoreVideo"
        Clipper2
)

target_include_directories(Widgies PRIVATE src)

set_target_properties(Widgies PROPERTIES
        RUNTIME_OUTPUT_DIRECTORY "${CMAKE_SOURCE_DIR}/dist"
        MACOSX_BUNDLE_ICON_FILE "Widgies.icns"
        MACOSX_BUNDLE_SHORT_VERSION_STRING "1.0"
)

target_compile_options(Widgies PRIVATE -fobjc-arc)

set(WIDGIES_CMAKE_EXECUTABLE "" CACHE FILEPATH "CMake executable")

if(WIDGIES_CMAKE_EXECUTABLE)
    target_compile_definitions(Widgies PRIVATE
        WIDGIES_CMAKE_EXECUTABLE="${WIDGIES_CMAKE_EXECUTABLE}"
    )
endif()

add_executable(SplashScreen
        "Splash Screen.mm"
        src/Render/Render.mm
        src/Render/Render.h
        src/Widget/Widget.mm
        src/Widget/Widget.h
        src/Widget/WidgetProtocol.cpp
        src/Widget/WidgetProtocol.h
        src/Helpers.h
        src/Window/Window.mm
        src/Window/Window.h
        src/Splash/Splash.cpp
        src/Splash/Splash.h
)

target_link_libraries(SplashScreen
        "-framework Cocoa"
        "-framework CoreGraphics"
        "-framework CoreVideo"
        Clipper2
)

target_include_directories(SplashScreen PRIVATE src)

set_target_properties(SplashScreen PROPERTIES
        RUNTIME_OUTPUT_DIRECTORY "${CMAKE_SOURCE_DIR}/assets"
)

target_compile_options(SplashScreen PRIVATE -fobjc-arc)
