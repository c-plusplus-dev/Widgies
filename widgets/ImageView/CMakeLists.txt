cmake_minimum_required(VERSION 3.20)
project(ImageView LANGUAGES CXX)

find_package(WidgiesSDK CONFIG REQUIRED)

add_executable(ImageView
    src/main.cpp
)

target_link_libraries(ImageView PRIVATE
    Widgies::SDK
)

target_compile_features(ImageView PRIVATE
    cxx_std_20
)

set_target_properties(ImageView PROPERTIES
    CXX_EXTENSIONS OFF
)
