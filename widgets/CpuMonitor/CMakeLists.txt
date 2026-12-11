cmake_minimum_required(VERSION 3.20)
project(CpuMonitor LANGUAGES CXX)

find_package(WidgiesSDK CONFIG REQUIRED)

add_executable(CpuMonitor
    src/main.cpp
    src/CpuMonitor.cpp
    src/CpuMonitor.hpp
)

target_link_libraries(CpuMonitor PRIVATE
    Widgies::SDK
)

target_compile_features(CpuMonitor PRIVATE
    cxx_std_20
)

set_target_properties(CpuMonitor PROPERTIES
    CXX_EXTENSIONS OFF
)