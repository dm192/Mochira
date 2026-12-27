#include "../../../../windows/src/feedback.h"
#include <CoreGraphics/CoreGraphics.h>

bool readAlpha(CGImageRef _Nonnull image, uint8_t * _Nonnull buffer);
void setAlpha(Shape * _Nonnull shape, const uint8_t * _Nonnull buffer);
void tint(uint32_t * _Nonnull pixels, int width, int height, uint32_t rgb);
