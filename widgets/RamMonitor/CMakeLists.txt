cmake_minimum_required(VERSION 3.20)
project(RamMonitor LANGUAGES CXX)

find_package(WidgiesSDK CONFIG REQUIRED)

add_executable(RamMonitor
    src/main.cpp
    src/RamMonitor.cpp
    src/RamMonitor.hpp
)

target_link_libraries(RamMonitor PRIVATE
    Widgies::SDK
)

target_compile_features(RamMonitor PRIVATE
    cxx_std_20
)

set_target_properties(RamMonitor PROPERTIES
    CXX_EXTENSIONS OFF
)
