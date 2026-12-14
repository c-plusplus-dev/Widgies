
#include <WidgiesSDK/WidgiesSDK.h>

#include <algorithm>
#include <array>
#include <string_view>

using namespace WidgiesSDK;

namespace {

struct Slide {
    std::string_view path;
    float width;
    float height;
};

constexpr std::array<Slide, 2> Slides{{
    {"ProfilePicture.jpg", 512.0F, 512.0F},
    {"Sequoia.jpg", 214.0F, 130.0F}
}};

constexpr float HoldDuration = 0.0F;
constexpr float TransitionDuration = 1.0F;

float easeInOut(float value) {
    return value * value * (3.0F - 2.0F * value);
}

void drawImageFit(
    Renderer& renderer,
    float x,
    float y,
    float width,
    float height,
    const Slide& slide,
    bool squircle = false
) {
    if (slide.width <= 0.0F || slide.height <= 0.0F ||
        width <= 0.0F || height <= 0.0F) {
        return;
    }

    const float scale = std::min(
        width / slide.width,
        height / slide.height
    );

    const float scaledWidth = slide.width * scale;
    const float scaledHeight = slide.height * scale;

    renderer.drawImage(
        x + (width - scaledWidth) * 0.5F,
        y + (height - scaledHeight) * 0.5F,
        scaledWidth,
        scaledHeight,
        slide.path,
        squircle
    );
}

}

int main() {
    Widget widget;

    std::size_t currentSlide = 0;
    bool transitioning = false;
    float elapsed = 0.0F;

    const float padding = 16.0F;
    const float halfPadding = padding / 2.0f;

    return widget.run([&](Widget& widget) {
        const float dt = std::clamp(widget.dt(), 0.0F, 0.25F);

        const float width = widget.width() - padding;
        const float height = widget.height() - padding;

        Renderer& renderer = widget.renderer();

        float progress = 0.0F;

        if (transitioning) {
            elapsed += dt;

            progress = std::clamp(
                elapsed / TransitionDuration,
                0.0F,
                1.0F
            );

            if (progress >= 1.0F) {
                currentSlide = (currentSlide + 1U) % Slides.size();
                transitioning = false;
                elapsed = 0.0F;
                progress = 0.0F;
            }
        } else {
            elapsed += dt;

            if (elapsed >= HoldDuration) {
                transitioning = true;
                elapsed = 0.0F;
            }
        }

        renderer.clear(Color::clear);

        renderer.fillRect(
            0.0F, 0.0F,
            width + padding, height + padding,
            Color::black,
            true
        );

        if (!transitioning) {
            drawImageFit(
                renderer,
                halfPadding, halfPadding,
                width, height,
                Slides[currentSlide],
                true
            );

            return;
        }

        const float eased = easeInOut(progress);

        const std::size_t nextSlide =
            (currentSlide + 1U) % Slides.size();

        const float offset = (width + halfPadding) * eased;

        // Old image exits to the left.
        drawImageFit(
            renderer,
            halfPadding - offset, halfPadding,
            width, height,
            Slides[currentSlide],
            true
        );

        // New image enters from the right, with a halfPadding gap.
        drawImageFit(
            renderer,
            halfPadding + width + halfPadding - offset,
            halfPadding,
            width, height,
            Slides[nextSlide],
            true
        );
    });
}
