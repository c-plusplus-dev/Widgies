//
// Created by Ayaan on 2026-12-09.
//

#ifndef WIDGIESSDK_RENDERER_H
#define WIDGIESSDK_RENDERER_H
#include <ostream>
#include <vector>

#include "Color.h"
#include "Config.h"
#include "Renderer.h"

WIDGIES_CODE_BEGIN

struct Command {
    virtual ~Command() = default;

    virtual void send(std::ostream& out) {}
};

struct Rect : Command {
    float x{}, y{}, w{}, h{};
    Color color;

    void send(std::ostream& out) override;
};

class Renderer {
public:
    Renderer() = default;

    bool sendCommands();

    void addRect(Rect rect);

private:
    std::vector<std::unique_ptr<Command>> _commands;
};

WIDGIES_CODE_END

#endif //WIDGIESSDK_RENDERER_H
