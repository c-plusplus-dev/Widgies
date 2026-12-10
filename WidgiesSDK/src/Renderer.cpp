//
// Created by Ayaan on 2026-12-09.
//

#include "WidgiesSDK/Renderer.h"

#include <iostream>

WIDGIES_CODE_BEGIN

bool Renderer::sendCommands() {
    if (_commands.empty())
        return true; // no items, but did not fail

    for (auto& command : _commands) {
        command->send(std::cout);
    }

    return true;
}

WIDGIES_CODE_END
