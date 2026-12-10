cmake_minimum_required(VERSION 3.20)
project(WidgiesSDK VERSION 0.1.0 LANGUAGES CXX)
include(GNUInstallDirs)
include(CMakePackageConfigHelpers)

add_library(WidgiesSDK src/Protocol.cpp src/Renderer.cpp src/WidgiesSDK.cpp)
add_library(Widgies::SDK ALIAS WidgiesSDK)
target_compile_features(WidgiesSDK PUBLIC cxx_std_20)
target_include_directories(WidgiesSDK PUBLIC
    $<BUILD_INTERFACE:${CMAKE_CURRENT_SOURCE_DIR}/include>
    $<INSTALL_INTERFACE:${CMAKE_INSTALL_INCLUDEDIR}>
)
set_target_properties(WidgiesSDK PROPERTIES\n    EXPORT_NAME SDK\n    CXX_EXTENSIONS OFF\n    POSITION_INDEPENDENT_CODE ON\n)
if(MSVC)
    target_compile_options(WidgiesSDK PRIVATE /W4 /permissive-)
else()
    target_compile_options(WidgiesSDK PRIVATE -Wall -Wextra -Wpedantic -Wconversion)
endif()

option(WIDGIES_SDK_BUILD_EXAMPLE "Build the standalone example widget" ON)
if(WIDGIES_SDK_BUILD_EXAMPLE)
    add_executable(WidgiesSDKExample examples/BasicWidget.cpp)
    target_link_libraries(WidgiesSDKExample PRIVATE Widgies::SDK)
endif()

install(TARGETS WidgiesSDK EXPORT WidgiesSDKTargets
    ARCHIVE DESTINATION ${CMAKE_INSTALL_LIBDIR}
    LIBRARY DESTINATION ${CMAKE_INSTALL_LIBDIR}
    RUNTIME DESTINATION ${CMAKE_INSTALL_BINDIR}
    INCLUDES DESTINATION ${CMAKE_INSTALL_INCLUDEDIR}
)
install(DIRECTORY include/ DESTINATION ${CMAKE_INSTALL_INCLUDEDIR})
install(EXPORT WidgiesSDKTargets FILE WidgiesSDKTargets.cmake NAMESPACE Widgies::
    DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/WidgiesSDK)

configure_package_config_file(cmake/WidgiesSDKConfig.cmake.in
    ${CMAKE_CURRENT_BINARY_DIR}/WidgiesSDKConfig.cmake
    INSTALL_DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/WidgiesSDK)
write_basic_package_version_file(${CMAKE_CURRENT_BINARY_DIR}/WidgiesSDKConfigVersion.cmake
    VERSION ${PROJECT_VERSION} COMPATIBILITY SameMajorVersion)
install(FILES
    ${CMAKE_CURRENT_BINARY_DIR}/WidgiesSDKConfig.cmake
    ${CMAKE_CURRENT_BINARY_DIR}/WidgiesSDKConfigVersion.cmake
    DESTINATION ${CMAKE_INSTALL_LIBDIR}/cmake/WidgiesSDK)
