#ifndef WIDGIES_RENDER_H
#define WIDGIES_RENDER_H

#include <cstdint>
#include <string>
#include <vector>
#include <CoreGraphics/CoreGraphics.h>

typedef enum OBJTYPE {
    OBJTYPE_RECT,
    OBJTYPE_TEXT,
    OBJTYPE_LINE,
    OBJTYPE_CIRCLE,
    OBJTYPE_IMAGE,
    OBJTYPE_OUTLINE_RECT
} OBJTYPE;

typedef void* MyView;
typedef void* Font;

struct Color {
    unsigned char r;
    unsigned char g;
    unsigned char b;
    unsigned char a = 255;
};

struct ColorRect {
    CGRect rect{};
    Color color {0, 0, 0};
    bool squircle = false;
};

struct OutlineRect {
    CGRect rect{};
    Color color {0, 0, 0};
    CGFloat thickness = 1.0;
    bool squircle = false;
};

struct Text {
    std::string text;
    Color color {255, 255, 255};
    CGPoint position;
    Font font;
    bool centered = false;
};

struct Line {
    CGPoint start{};
    CGPoint end{};
    Color color {255, 0, 0};
    CGFloat thickness{};
    bool buttLinecap = false;
};

struct Circle {
    CGPoint center{};
    CGFloat radius{};
    Color color {0, 0, 255};
    bool filled = true;
    CGFloat thickness = 1.0;
};

struct Image {
    std::string imagePath;
    CGRect rect{};
    bool squircle = false;
};

enum class ViewInputType : std::uint16_t {
    Key = 1,
    MouseMove = 2,
    MouseButton = 3,
    MouseScroll = 4,
    Focus = 5
};

struct ViewInputEvent {
    ViewInputType type{};
    std::uint32_t keyCode{};
    bool pressed{};
    bool repeat{};
    std::uint8_t button{};
    float x{};
    float y{};
    float deltaX{};
    float deltaY{};
    bool focused{};
};

MyView createView(CGRect frame);
void addRectToDraw(MyView view, ColorRect rect);
void addOutlineRectToDraw(MyView view, OutlineRect rect);
void addTextToDraw(MyView view, Text text);
void addLineToDraw(MyView view, Line line);
void addCircleToDraw(MyView view, Circle circle);
void addImageToDraw(MyView view, Image image);
std::vector<ViewInputEvent> takeInputEvents(MyView view);

typedef CGPoint (*DragCallback)(MyView view, CGPoint proposedOrigin, unsigned long modifierFlags);
void setDragCallback(DragCallback callback);

Font LoadFontFromFile(std::string &filePath, CGFloat fontSize);
Font FontWithSize(Font baseFont, CGFloat fontSize);

#endif // WIDGIES_RENDER_H
