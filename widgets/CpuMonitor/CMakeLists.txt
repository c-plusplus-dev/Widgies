cmake_minimum_required(VERSION 4.0)
project(CpuMonitor)

add_executable(CpuMonitor
    src/main.cpp
)

target_link_libraries(CpuMonitor
    PRIVATE
        Widgies::SDK
)
