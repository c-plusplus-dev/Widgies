cmake_minimum_required(VERSION 4.0)
project(WidgiesSDK)

set(CMAKE_CXX_STANDARD 20)

add_library(WidgiesSDK STATIC
        include/WidgiesSDK/WidgiesSDK.h
        src/WidgiesSDK.cpp
        include/WidgiesSDK/Config.h
        src/Renderer.cpp
        include/WidgiesSDK/Renderer.h
        include/WidgiesSDK/Color.h
)

target_include_directories(WidgiesSDK
    PUBLIC
        "include"
)
