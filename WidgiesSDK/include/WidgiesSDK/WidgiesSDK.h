//
// Created by Ayaan on 2026-12-09.
//

#ifndef WIDGIES_WIDGIESSDK_H
#define WIDGIES_WIDGIESSDK_H
#include <functional>

#include "Config.h"

WIDGIES_CODE_BEGIN

class Widget {
public:
    using LoopFunction = std::function<void(Widget&)>;

    Widget() = default;

    int run(const LoopFunction& function);

private:
};

WIDGIES_CODE_END

#endif //WIDGIES_WIDGIESSDK_H
