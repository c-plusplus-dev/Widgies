//
// Created by Ayaan on 2026-12-09.
//

#ifndef WIDGIESSDK_COLOR_H
#define WIDGIESSDK_COLOR_H
#include <cstdint>

#include "Config.h"

WIDGIES_CODE_BEGIN

struct Color {
    uint8_t r{}, g{}, b{}, a = 255;

    static const Color clear;
    static const Color white;
    static const Color black;
    static const Color red;
    static const Color green;
    static const Color blue;
    // TODO: add more colors
};

inline const Color Color::clear = {0, 0, 0, 0};

inline const Color Color::white = {255, 255, 255};
inline const Color Color::black = {0, 0, 0};
inline const Color Color::red = {255, 0, 0};
inline const Color Color::green = {0, 255, 0};
inline const Color Color::blue = {0, 0, 255};

WIDGIES_CODE_END

#endif //WIDGIESSDK_COLOR_H
