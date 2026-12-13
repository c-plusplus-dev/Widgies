cmake_minimum_required(VERSION 3.20)
project(Clock LANGUAGES CXX)

find_package(WidgiesSDK CONFIG REQUIRED)

add_executable(Clock
    src/main.cpp
)

target_link_libraries(Clock PRIVATE
    Widgies::SDK
)

target_compile_features(Clock PRIVATE
    cxx_std_20
)

set_target_properties(Clock PROPERTIES
    CXX_EXTENSIONS OFF
)
