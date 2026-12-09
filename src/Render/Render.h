#ifndef WIDGIES_RENDER_H
#define WIDGIES_RENDER_H

#include <string>
#include <CoreGraphics/CoreGraphics.h>

typedef enum OBJTYPE {
    OBJTYPE_RECT,
    OBJTYPE_TEXT,
    OBJTYPE_LINE,
    OBJTYPE_CIRCLE,
    OBJTYPE_IMAGE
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
    bool filled = true; // if false → just stroke
    CGFloat thickness = 1.0;
};

struct Image {
    std::string imagePath;
    CGRect rect{};
    bool squircle = false;
};

MyView createView(CGRect frame);
void addRectToDraw(MyView view, ColorRect rect);
void addTextToDraw(MyView view, Text text);
void addLineToDraw(MyView view, Line line);
void addCircleToDraw(MyView view, Circle circle);
void addImageToDraw(MyView view, Image image);

// Called continuously while a widget's window is being dragged. Given
// the window's proposed new origin (Cocoa's native bottom-left-origin
// screen coordinates) and the current event's modifier flags (NSEvent's
// modifierFlags, e.g. check bit (1 << 17) / NSEventModifierFlagShift),
// returns the origin the window should actually be moved to -- an
// identity passthrough for now, but this is where resistance/snapping
// will hook in later. Also, it's the right place to keep the widget's own x/y
// in sync with the drag as it happens.
typedef CGPoint (*DragCallback)(MyView view, CGPoint proposedOrigin, unsigned long modifierFlags);
void setDragCallback(DragCallback callback);

Font LoadFontFromFile(std::string &filePath, CGFloat fontSize);

#endif // WIDGIES_RENDER_H
