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

constexpr float HoldDuration = 1.0F;
constexpr float TransitionDuration = 0.5F;
}

int main() {
    Widget widget;

    std::size_t currentSlide = 0;
    bool transitioning = false;
    float elapsed = 0.0F;
    float displayedWidth = Slides[0].width;
    float displayedHeight = Slides[0].height;
    float transitionStartWidth = displayedWidth;
    float transitionStartHeight = displayedHeight;

    return widget.run([&](Widget& widget) {
        const float dt = std::clamp(widget.dt(), 0.0F, 0.25F);

        if (!transitioning) {
            elapsed += dt;
            if (elapsed >= HoldDuration) {
                elapsed = 0.0F;
                transitioning = true;
                transitionStartWidth = displayedWidth;
                transitionStartHeight = displayedHeight;
            }
        } else {
            elapsed += dt;
            const float progress =
                std::clamp(elapsed / TransitionDuration, 0.0F, 1.0F);
            const float eased = progress * progress * (3.0F - 2.0F * progress);

            const std::size_t nextSlide = (currentSlide + 1U) % Slides.size();
            displayedWidth = transitionStartWidth
                + (Slides[nextSlide].width - transitionStartWidth) * eased;
            displayedHeight = transitionStartHeight
                + (Slides[nextSlide].height - transitionStartHeight) * eased;

            if (progress >= 1.0F) {
                currentSlide = nextSlide;
                displayedWidth = Slides[currentSlide].width;
                displayedHeight = Slides[currentSlide].height;
                transitioning = false;
                elapsed = 0.0F;
            }
        }

        Renderer& renderer = widget.renderer();
        renderer.clear(Color::black);
        renderer.drawImage(
            0.0F, 0.0F,
            displayedWidth, displayedHeight,
            Slides[currentSlide].path,
            true
        );
    });
}
