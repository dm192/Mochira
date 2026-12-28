#include "Feedback.h"

// Swift's CGContext initializer requires a color space even for alpha-only data.
bool readAlpha(CGImageRef image, uint8_t *buffer) {
    size_t width = CGImageGetWidth(image), height = CGImageGetHeight(image);
    CGContextRef context = CGBitmapContextCreate(buffer, width, height, 8, width,
                                                NULL, kCGImageAlphaOnly);
    if (!context) return false;
    CGContextDrawImage(context, CGRectMake(0, 0, width, height), image);
    CGContextRelease(context);
    return true;
}

void setAlpha(Shape *shape, const uint8_t *buffer) {
    memcpy(shape->alpha, buffer, shape->width * shape->height);
    prepare(shape);
}

void tint(uint32_t *pixels, int width, int height, uint32_t rgb) {
    for (int y = 0; y < height; ++y) {
        for (int x = 0; x < width; ++x) {
            uint32_t *pixel = &pixels[y * SIDE + x];
            // Keep the mask coverage and premultiply the replacement color
            // so translucent edges blend correctly in the AppKit panel.
            uint32_t a = *pixel >> 24;
            uint32_t red = (rgb >> 16) * a / 255;
            uint32_t green = ((rgb >> 8) & 255) * a / 255;
            uint32_t blue = (rgb & 255) * a / 255;
            *pixel = (a << 24) | (red << 16) | (green << 8) | blue;
        }
    }
}
