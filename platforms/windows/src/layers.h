// MOT2 contains no pointers, executable code or filesystem references.
// The Python compiler writes little-endian data. Windows targets are x64.
#pragma once
#include "feedback.h"

enum { SURFACE = 640, CENTER = SURFACE/2, MAX_EFFECTS = 8, MAX_IMAGES = 32 };
typedef struct {
    int16_t x, y, rotation, radius, width;
    uint8_t scale, opacity, red, green, blue, frame, tint, reserved;
} KeySample;
typedef struct {
    uint8_t type, trigger, buttons, images;
    uint16_t delay, duration, count, length, seed;
    uint8_t atlas, reserved;
    KeySample keys[65];
} Effect;
typedef struct {
    uint8_t magic[4], base[3952], count, cursor, images, reserved;
    KeySample cursorKeys[3][4][65];
    // The image bytes begin immediately after the last populated Effect.
    uint8_t payload[sizeof(Effect)*MAX_EFFECTS + 64*64*4*MAX_IMAGES];
} Scene;
_Static_assert(sizeof(KeySample)==18 && sizeof(Effect)==1186, "MOT2 ABI");

static Effect effectAt(const Scene *scene, int index) {
    Effect e;
    memcpy(&e, scene->payload + index*sizeof e, sizeof e);
    return e;
}

static int validScene(const Scene *s, size_t bytes) {
    if (bytes < sizeof(*s)-sizeof(s->payload) || memcmp(s->magic,"MOT2",4) ||
        memcmp(s->base,"MOT1",4) || s->count>MAX_EFFECTS || s->cursor>s->count ||
        s->images>MAX_IMAGES || bytes != sizeof(*s)-sizeof(s->payload)
            + sizeof(Effect)*s->count + 16384u*s->images) return 0;
    int total=0, trails=0;
    for (int i=0;i<s->count;i++) {
        Effect e=effectAt(s,i);
        if (e.type>3 || e.trigger>5 || e.buttons>7 || e.delay>10000 ||
            !e.duration || e.duration>10000 || e.atlas+e.images>s->images ||
            (e.type==3 && !e.images)) return 0;
        if (e.type==1) total+=e.count;
        if (e.type==2) trails+=e.length;
        for (int j=0;j<=64;j++) {
            KeySample k=e.keys[j];
            if (k.radius<0 || k.radius>256 || k.width<0 || k.width>32 ||
                k.scale<50 || k.scale>150) return 0;
        }
    }
    return total<=256 && trails<=128;
}

typedef struct {
    int branch, phase, used, x[128], y[128];
    double began[6];
} Playhead;

// All coordinates below are local to a bounded, transparent overlay.
static void blend(uint32_t *dst,int x,int y,unsigned rgb,unsigned a) {
    if ((unsigned)x>=SURFACE || (unsigned)y>=SURFACE || !a) return;
    uint32_t *p=&dst[y*SURFACE+x], old=*p;
    unsigned inv=255-a;
    uint32_t out=(a+(old>>24)*inv/255)<<24;
    for (int shift=0;shift<24;shift+=8)
        out|=((((old>>shift)&255)*inv+((rgb>>shift)&255)*a)/255)<<shift;
    *p=out;
}

static void circle(uint32_t *dst,int x,int y,int r,int width,unsigned rgb,unsigned a) {
    int inner=r>width?r-width:0;
    for (int dy=-r;dy<=r;dy++) {
        int outer=(int)sqrt(r*r-dy*dy);
        int gap=abs(dy)<inner?(int)sqrt(inner*inner-dy*dy):0;
        for (int dx=-outer;dx<=outer;dx++) {
            if (abs(dx)<gap) continue;
            blend(dst,x+dx,y+dy,rgb,a);
        }
    }
}

static double randomUnit(uint32_t *seed) {
    *seed=*seed*1664525u+1013904223u;
    return *seed/4294967296.;
}

static int drawEffect(const Scene *s, const Effect *e, const Playhead *p,
                      double now,int x,int y,uint32_t *dst) {
    if (!(e->buttons & (1u<<(p->branch-1))) || p->began[e->trigger]<0) return 0;
    double elapsed=now-p->began[e->trigger]-e->delay;
    if (elapsed<0) return 1;
    if (elapsed>=e->duration) return 0;
    KeySample k=e->keys[(int)round(64*elapsed/e->duration)];
    unsigned rgb=(k.red<<16)|(k.green<<8)|k.blue;
    int cx=CENTER+k.x, cy=CENTER+k.y, r=k.radius*k.scale/100;
    double angle=k.rotation*3.141592653589793/180;
    if (e->type==0) {
        circle(dst,cx,cy,r,k.width,rgb,k.opacity);
    } else if (e->type==1) {
        uint32_t seed=e->seed;
        for (int i=0;i<e->count;i++) {
            double a=angle+randomUnit(&seed)*6.283185307;
            double radius=r*(.25+randomUnit(&seed));
            circle(dst,cx+(int)(cos(a)*radius),cy+(int)(sin(a)*radius),
                   1+(int)(3*randomUnit(&seed)),4,rgb,k.opacity);
        }
    } else if (e->type==2) {
        int n=p->used<e->length?p->used:e->length;
        for (int i=0;i<n;i++)
            circle(dst,cx+p->x[i]-x,cy+p->y[i]-y,8*(n-i)/n,8,rgb,k.opacity*(n-i)/n);
    } else {
        const uint8_t *image=s->payload+sizeof(Effect)*s->count+16384*(e->atlas+k.frame%e->images);
        double c=cos(angle)*100/k.scale, sn=sin(angle)*100/k.scale;
        for(int j=-68;j<=68;j++) for(int i=-68;i<=68;i++) {
            int u=(int)floor(c*i+sn*j+32), v=(int)floor(c*j-sn*i+32);
            if ((unsigned)u>=64 || (unsigned)v>=64) continue;
            const uint8_t *q=image+4*(v*64+u);
            blend(dst,cx+i,cy+j,(q[0]<<16)|(q[1]<<8)|q[2],q[3]*k.opacity/255);
        }
    }
    return 1;
}
