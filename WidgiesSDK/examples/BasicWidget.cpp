#include <WidgiesSDK/WidgiesSDK.h>

using namespace WidgiesSDK;

int main() {
    Widget widget;

    return widget.run([](Widget& widget) {
        auto& renderer = widget.renderer();

        renderer.clear(Color::black);
        renderer.fillRect(12.0F, 12.0F, 180.0F, 48.0F, Color::green);
        renderer.drawText(20.0F, 42.0F, 18.0F, Color::black, "Hello, Widgies!");
    });
}
