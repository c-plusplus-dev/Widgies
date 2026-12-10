#ifndef WIDGIESSDK_WIDGIESSDK_H
#define WIDGIESSDK_WIDGIESSDK_H

#include <cstdint>
#include <functional>
#include <vector>

#include "Config.h"
#include "Input.h"
#include "Renderer.h"

WIDGIES_CODE_BEGIN

class Widget {
public:
    using LoopFunction = std::function<void(Widget&)>;

    Widget() = default;
    Widget(const Widget&) = delete;
    Widget& operator=(const Widget&) = delete;

    // Blocks until the host requests shutdown or the IPC connection closes.
    // Returns 0 on a clean shutdown and non-zero on a protocol/runtime error.
    int run(const LoopFunction& function);

    [[nodiscard]] float dt() const noexcept { return _dt; }
    [[nodiscard]] float width() const noexcept { return _width; }
    [[nodiscard]] float height() const noexcept { return _height; }
    [[nodiscard]] std::uint64_t frameNumber() const noexcept { return _frameNumber; }
    [[nodiscard]] const std::vector<InputEvent>& events() const noexcept { return _events; }
    [[nodiscard]] Renderer& renderer() noexcept { return _renderer; }

private:
    float _dt{};
    float _width{};
    float _height{};
    std::uint64_t _frameNumber{};
    std::vector<InputEvent> _events;
    Renderer _renderer;
};

WIDGIES_CODE_END

#endif
