# WidgiesSDK

Standalone C++20 SDK for writing persistent Widgies widget processes. This directory builds independently and is not integrated into the Widgies host application.

## Requirements

- CMake 3.20+
- A C++20 compiler

## Build

    cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
    cmake --build build

The default build also creates WidgiesSDKExample. It expects to be launched by a host that speaks the protocol on stdin/stdout.

## Install

    cmake --install build --prefix /path/to/widgies-sdk

A separate widget project can then use:

    find_package(WidgiesSDK CONFIG REQUIRED)
    add_executable(MyWidget src/main.cpp)
    target_link_libraries(MyWidget PRIVATE Widgies::SDK)

## Minimal widget

    #include <WidgiesSDK/WidgiesSDK.h>

    using namespace WidgiesSDK;

    int main() {
        Widget widget;

        return widget.run([](Widget& widget) {
            auto& renderer = widget.renderer();
            renderer.clear(Color::black);
            renderer.fillRect(10, 10, 100, 40, Color::green);
            renderer.drawText(14, 36, 16, Color::white, "Hello!");
        });
    }

The callback executes once per frame requested by the host. The process remains alive between callbacks, so normal C++ objects retain their state. The host owns scheduling; targetFrameMS is a host-side manifest setting.

## API

- Widget::dt(): elapsed seconds supplied for this frame.
- Widget::width() / height(): current logical widget dimensions.
- Widget::frameNumber(): zero-based callback number.
- Widget::events(): input events for this frame.
- Widget::renderer(): drawing-command recorder.

Renderer operations: clear, fillRect, drawRect, drawLine, fillCircle, drawCircle, drawText.

Commands are batched into one FrameResult message and cleared before the next callback. Commands are emitted in call order.

## IPC

See PROTOCOL.md for the byte-level contract. stdout is reserved for protocol bytes. Diagnostics belong on stderr.

## Deliberate boundaries

This SDK implements only the widget-side process protocol and drawing-command API. It does not launch processes, create windows, render graphics, parse manifests, or modify the Widgies host. Host integration is a separate project.
