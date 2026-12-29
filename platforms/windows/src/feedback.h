// Shared by Win32, the macOS Feedback target and the pixel tests.
#pragma once
#include <math.h>
#include <stdint.h>

enum { MAX_CURSOR = 256, PAD = 4, SIDE = MAX_CURSOR + 2 * PAD };
typedef struct {
    int width, height, hot_x, hot_y;
    uint8_t alpha[MAX_CURSOR * MAX_CURSOR];
    uint8_t edge[SIDE * SIDE];
} Shape;

typedef struct {
    int buttons;
    double start, from, scale, light;
} Pulse;

#include "motion.h"

// Times in milliseconds. Match MenuCursorContainer's OutQuint and OutElastic.
static int advance(Pulse *p, int buttons, double now) {
    // The bitmask tracks both buttons. Only the last release starts recovery.
    if (buttons != p->buttons) {
        if (buttons & ~p->buttons) {
            p->start = now;
            p->from = 1.;
        } else if (!buttons) {
            double t = fmin(1., (now - p->start) / 800.);
            p->from = .9 + .1 * pow(1. - t, 5.);
            p->start = now;
        }
        p->buttons = buttons;
    }
    if (!buttons && !p->from) return 0;
    double t = fmin(1., (now - p->start) / (buttons ? 800. : 500.));
    double fade = pow(1. - t, 5.);
    p->light = buttons ? 1. - fade : fade;
    if (buttons) {
        p->scale = .9 + .1 * fade;
    } else if (t < 1.) {
        p->scale = 1. - (1. - p->from) * exp2(-10.*t) * cos(20.9439510239*t);
    } else {
        p->scale = 1.;
        p->from = 0.;
        return 0;
    }
    return 1;
}

static int coverage(const Shape *s, int x, int y) {
    if (x < 0 || y < 0 || x >= s->width || y >= s->height) return 0;
    return s->alpha[y*s->width + x];
}

// A narrow contour remains visible outside opaque lines (e.g. the I-beam).
// Cache it once per cursor; never create a halo around the hot spot.
static void prepare(Shape *s) {
    int r = 1 + (s->width >= 48) + (s->width >= 96);
    for (int y = -PAD; y < s->height + PAD; ++y) {
        for (int x = -PAD; x < s->width + PAD; ++x) {
            int peak = 0;
            for (int j = -r; j <= r; ++j)
                for (int i = -r; i <= r; ++i)
                    if (i*i + j*j <= r*r + 1) {
                        int a = coverage(s, x+i, y+j);
                        if (a > peak) peak = a;
                    }
            s->edge[(y+PAD)*SIDE+x+PAD] = (uint8_t)peak;
        }
    }
}

// Bilinear sampling uses transparent pixels outside the mask. Clamping
// to the edge instead would stretch opaque strokes during the rebound.
static double sample(const Shape *s, double u, double v) {
    int x = (int)floor(u), y = (int)floor(v);
    double fx = u-x, fy = v-y;
    return (1-fy)*((1-fx)*coverage(s,x,y) + fx*coverage(s,x+1,y))
         + fy*((1-fx)*coverage(s,x,y+1) + fx*coverage(s,x+1,y+1));
}

static void render(const Shape *s, const Pulse *p, uint32_t *dst) {
    // Inverse-map pixel centres around the actual hotspot. Keep the highlight
    // inside the current shape, even for long diagonal or split cursors.
    for (int y = -PAD; y < s->height + PAD; ++y) {
        double v = (y + .5 - s->hot_y)/p->scale + s->hot_y - .5;
        for (int x = -PAD; x < s->width + PAD; ++x) {
            int k = (y+PAD)*SIDE+x+PAD;
            double u = (x + .5 - s->hot_x)/p->scale + s->hot_x - .5;
            double body = fmin(255., 2. * sample(s,u,v));
            double src = coverage(s, x, y);
            double rim = .65 * (s->edge[k] - src);
            // A half-transparent body already attenuates the layer beneath it.
            // Avoid attenuating it again; keep thin antialiased edges soft.
            double a = fmax(rim, fmin(body, 2. * src));
            uint32_t alpha = (uint32_t)(p->light * a + .5);
            // Premultiplied BGRA, osu! Pink #ff66aa.
            dst[k] = (alpha<<24) | (alpha<<16) | ((alpha*102/255)<<8) | (alpha*170/255);
        }
    }
}
