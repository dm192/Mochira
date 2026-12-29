// MOT1 is fixed size. No paths, user expressions or variable offsets in the timer.
#pragma once
#include <stdio.h>
#include <string.h>
typedef struct {
    unsigned char data[3952];
    int branch, dragging;
    unsigned rgb;
    double initialTint, x, y;
} Motion;

static inline int loadMotion(Motion *m, const void *data, size_t size) {
    m->branch = 0;
    if (size != sizeof(m->data) || memcmp(data, "MOT1", 4)) return 0;
    memcpy(m->data, data, size);
    return 1;
}

static inline int scripted(Motion *m, Pulse *p, int buttons, double now, double x, double y) {
    if (buttons != p->buttons) {
        m->dragging = 0;
        if (buttons) m->branch = buttons;
        m->x = x;
        m->y = y;
        p->from = p->scale ? p->scale : 1;
        m->initialTint = p->light;
        p->start = now;
        p->buttons = buttons;
    }
    if (!m->branch) return 0;
    const unsigned char *base = m->data + 4 + 1316 * (m->branch - 1);
    if (!base[3]) {
        p->scale = 1;
        p->light = 0;
        return buttons != 0;
    }
    if (buttons && !m->dragging && (fabs(x-m->x) > 2 || fabs(y-m->y) > 2)) {
        m->dragging = 1;
        p->start = now;
    }
    unsigned ms = (unsigned)fmax(0, now - p->start);
    unsigned press = base[0] + 256u * base[1];
    int state = !buttons ? 3 : m->dragging ? 2 : ms >= press;
    if (state == 1) ms -= press;
    const unsigned char *track = base + 329 * state;
    unsigned duration = track[0] + 256u * track[1];
    int done = !duration || (track[2] && ms >= duration * track[2]);
    unsigned i = done ? 64 : (ms % duration) * 64 / duration;
    const unsigned char *f = track + 4 + i * 5;
    double correction = state == 3 ? 1. - i / 64. : 0;
    p->scale = fmin(1.5, fmax(.5, f[0] / 100. + correction * (p->from - track[4] / 100.)));
    p->light = fmin(1, fmax(0, f[1] / 255. + correction * (m->initialTint - track[5] / 255.)));
    m->rgb = (f[2] << 16) | (f[3] << 8) | f[4];
    if (!buttons && done) m->branch = 0;
    return m->branch != 0;
}
