#include <assert.h>
#include "../platforms/windows/src/feedback.h"

int main(void) {
    unsigned char table[3952];
    Motion m = {0};
    Pulse p = {0};
    assert(fread(table, 1, sizeof(table), stdin) == sizeof(table));
    assert(!loadMotion(&m, table, 4));
    assert(loadMotion(&m, table, sizeof(table)));
    assert(scripted(&m,&p,1,0,0,0) && p.scale == 1);
    assert(scripted(&m,&p,1,800,0,0) && p.scale == .9 && p.light == 1);
    assert(scripted(&m,&p,1,810,10,10) && m.dragging);
    assert(scripted(&m,&p,0,820,10,10) && p.scale == .9);
    assert(!scripted(&m,&p,0,1320,10,10) && p.scale == 1);
    assert(scripted(&m,&p,2,1500,0,0) && m.branch == 2);
    assert(scripted(&m,&p,3,1501,0,0) && m.branch == 3);
    return 0;
}
