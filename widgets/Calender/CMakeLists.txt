cmake_minimum_required(VERSION 3.20)
project(Calender LANGUAGES CXX)

find_package(WidgiesSDK CONFIG REQUIRED)

add_executable(Calender
    src/main.cpp
)

target_link_libraries(Calender PRIVATE
    Widgies::SDK
)

target_compile_features(Calender PRIVATE
    cxx_std_20
)

set_target_properties(Calender PROPERTIES
    CXX_EXTENSIONS OFF
)
