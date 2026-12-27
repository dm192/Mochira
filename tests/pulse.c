// Feed real alpha planes through the exact renderer used by Mochira.
#include <assert.h>
#include <stdio.h>
#include "../platforms/windows/src/feedback.h"
#ifdef _WIN32
#include <fcntl.h>
#include <io.h>
#endif

static Shape shape;
static uint32_t result[SIDE * SIDE];

static void timing(void) {
    Pulse p = {0};
    assert(!advance(&p, 0, 0));
    assert(advance(&p, 1, 10) && p.scale == 1 && p.light == 0);
    assert(advance(&p, 1, 50));
    double partial = p.scale;
    assert(partial > .97 && partial < .99);
    assert(advance(&p, 0, 50) && p.scale == partial && p.light == 1);
    assert(advance(&p, 0, 125) && p.scale > 1);
    assert(advance(&p, 2, 150) && p.scale == 1 && p.light == 0);
    assert(advance(&p, 3, 200) && p.light == 0);
    assert(advance(&p, 1, 1000) && p.scale == .90 && p.light == 1);
    assert(advance(&p, 1, 5000) && p.scale == .90);
    assert(advance(&p, 0, 5001) && p.light == 1);
    assert(!advance(&p, 0, 5501) && p.scale == 1 && p.light == 0);
}

int main(void) {
#ifdef _WIN32
    _setmode(_fileno(stdin), _O_BINARY);
    _setmode(_fileno(stdout), _O_BINARY);
#endif
    timing();
    uint8_t header[3];
    while (fread(header, 1, 3, stdin) == 3) {
        int n = header[0];
        shape.width = shape.height = n;
        shape.hot_x = header[1];
        shape.hot_y = header[2];
        assert(n && fread(shape.alpha, n, n, stdin) == (size_t)n);
        prepare(&shape);
        Pulse p = {0};
        advance(&p, 1, 0);
        advance(&p, 1, 900);
        render(&shape, &p, result);
        for (int y = 0; y < n + 2*PAD; y++)
            if (fwrite(result + y*SIDE, 4, n + 2*PAD, stdout) != (size_t)n + 2*PAD)
                return 1;
    }
    return ferror(stdin) || ferror(stdout);
}
