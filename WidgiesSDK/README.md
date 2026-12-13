# WidgiesSDK

Standalone C++20 SDK for writing persistent Widgies widget processes. The SDK builds independently from the Widgies application.

## Requirements

- CMake 3.20+
- A C++20 compiler

## Build

    cmake -S . -B build -DCMAKE_BUILD_TYPE=Release
    cmake --build build

The default build also creates WidgiesSDKExample. It expects to be launched by the Widgies host, which supplies the binary protocol over stdin/stdout.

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

The callback executes once per frame requested by the host. The process remains alive between callbacks, so normal C++ objects retain their state. The host owns frame scheduling; targetFrameMS is a host-side manifest setting.

## Widget manifest

The Widgies host looks for an executable at build/<executable>, relative to the widget directory. A widget can either provide that executable beforehand or ask Widgies to build it with CMake:

    [widget]
    name = "MyWidget"
    id = "io.example.mywidget"
    version = "1.0.0"
    width = 240
    height = 100

    [build]
    executable = "MyWidget"
    cmake = true

    [runtime]
    targetFrameMS = 1000

Set cmake to true to enable automatic compilation. Widgies runs CMake configuration and builds the Release configuration when the widget is loaded. CMake must be available on PATH, and the widget directory must contain a CMakeLists.txt. The CMake target name is inferred from the executable filename (MyWidget in this example). The executable is expected at build/<executable>. CMake's runtime output directory is set accordingly. Subsequent loads use CMake's incremental build behavior.

Omit cmake or set it to false to use a prebuilt executable instead. [build].executable is required for SDK widgets. Older Gum widget manifests without that key continue to use the Gum compiler.

width and height are optional. When both are provided, they define the widget's logical size. Otherwise, the host starts with a 220 by 100 point provisional size and derives a content size from the initial frame. Specifying a size is recommended for widgets whose layout depends on widget.width() or widget.height().

Older Gum widget manifests with a top-level targetFrameMS remain supported.

## API

- Widget::dt(): elapsed seconds supplied for this frame.
- Widget::width() / height(): current logical widget dimensions.
- Widget::frameNumber(): zero-based callback number.
- Widget::events(): input events delivered with the current frame.
- Widget::renderer(): drawing-command recorder.

Renderer operations: clear, fillRect, drawRect, drawLine, fillCircle, drawCircle, drawText, and drawImage. drawImage loads a file from the widget's resources/ directory; pass a relative path such as `ProfilePicture.jpg`.

Commands are batched into one FrameResult message and cleared before the next callback. Commands are emitted in call order.

## IPC

See PROTOCOL.md for the byte-level contract. stdout is reserved exclusively for protocol bytes. Write diagnostics to stderr. Do not print debug text to stdout from a widget.

## Boundaries

The SDK implements the widget-side process protocol and drawing-command API. It does not create host windows or perform host rendering. Those responsibilities live in the Widgies application.
