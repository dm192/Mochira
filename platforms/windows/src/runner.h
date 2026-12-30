// Per-session service. All renderer state belongs to the message thread.
// No input hooks, cursor replacement, tray owner or interactive controls.
#include <strsafe.h>
#include "layers.h"
enum { RELOAD = WM_APP+10, RESET_GESTURE };
static const wchar_t settings[]=L"Software\\Mochira";
#include "service.h"

static Scene scenes[2];
static Scene *scene=&scenes[0];
static int format, buttons;
static Pulse pulse;
static Motion script;
static Playhead play;
static BOOL polling;

static void resetGesture(HWND hwnd) {
    buttons=0;
    pulse=(Pulse){0};
    play=(Playhead){0};
    script.branch=0;
    if (!polling) KillTimer(hwnd,1);
    ShowWindow(hwnd,SW_HIDE);
}

// Validate the inactive buffer before interrupting a gesture. No file access
// or decoding takes place in the raw input and frame callbacks.
static BOOL reload(HWND hwnd) {
    WCHAR path[MAX_PATH];
    DWORD n=GetEnvironmentVariableW(L"APPDATA",path,MAX_PATH);
    if (!n || n>=MAX_PATH-24) return FALSE;
    wcscat(path,L"\\mochira\\profile.bin");
    Scene *next=scene==scenes ? scenes+1 : scenes;
    FILE *file=_wfopen(path,L"rb");
    int version=0;
    if (file) {
        size_t bytes=fread(next,1,sizeof *next,file);
        int ok=fgetc(file)==EOF && !ferror(file);
        fclose(file);
        if (!ok) return FALSE;
        if (bytes==3952 && !memcmp(next,"MOT1",4)) {
            memmove(next->base,next,3952);
            version=1;
        } else if (validScene(next,bytes)) version=2;
        else return FALSE;
    } else if (errno!=ENOENT) return FALSE;
    resetGesture(hwnd);
    scene=next;
    format=version;
    if (version) loadMotion(&script,scene->base,3952);
    return TRUE;
}

static void drawCursor(const Shape *shape,const KeySample *key) {
    static uint32_t mask[SIDE*SIDE];
    render(shape,&pulse,mask);
    unsigned rgb=format?script.rgb:0xff66aa;
    double angle=key?key->rotation*3.141592653589793/180:0;
    double c=cos(angle), sn=sin(angle);
    for(int j=0;j<shape->height+PAD*2;j++) for(int i=0;i<shape->width+PAD*2;i++) {
        unsigned a=mask[j*SIDE+i]>>24;
        if (!a) continue;
        int x=i-PAD-shape->hot_x,y=j-PAD-shape->hot_y;
        blend(pixels,CENTER+(int)round(x*c-y*sn)+(key?key->x:0),
              CENTER+(int)round(y*c+x*sn)+(key?key->y:0),rgb,key?a*key->opacity/255:a);
    }
}

static void tick(HWND hwnd) {
    static Shape shape;
    static HCURSOR cached;
    static double refreshed;
    if(!feedbackEnabled) { resetGesture(hwnd); return; }
    if(polling) buttons=((GetAsyncKeyState(VK_LBUTTON)&0x8000)?1:0) |
                         ((GetAsyncKeyState(VK_RBUTTON)&0x8000)?2:0);
    if(!buttons && !play.branch) return;
    CURSORINFO ci={.cbSize=sizeof(ci)};
    if(!GetCursorInfo(&ci) || !(ci.flags&CURSOR_SHOWING) ||
       (ci.flags&CURSOR_SUPPRESSED) || !ci.hCursor) { resetGesture(hwnd); return; }
    int x=ci.ptScreenPos.x,y=ci.ptScreenPos.y;
    double now=(double)GetTickCount64();
    if(buttons && buttons!=pulse.buttons) {
        play=(Playhead){.branch=buttons};
        for(int i=0;i<6;i++) play.began[i]=-1;
        play.began[0]=now;
    }
    int active=format?scripted(&script,&pulse,buttons,now,x,y):advance(&pulse,buttons,now);
    const KeySample *key=NULL;
    if(format==2) {
        const unsigned char *base=script.data+4+1316*(play.branch-1);
        if(!base[3]) {resetGesture(hwnd);return;}
        unsigned press=base[0]+256u*base[1];
        int phase=!buttons?3:script.dragging?2:now-pulse.start>=press;
        if(phase!=play.phase) {
            play.phase=phase;
            play.began[phase]=now;
            if(phase==3) play.began[2]=-1;
        }
        const unsigned char *track=base+329*phase;
        unsigned duration=track[0]+256u*track[1],ms=(unsigned)(now-play.began[phase]);
        unsigned idx=(!duration || (track[2] && ms>=duration*track[2]))?64:(ms%duration)*64/duration;
        key=&scene->cursorKeys[play.branch-1][phase][idx];
        if(!play.used || x!=play.x[0] || y!=play.y[0]) {
            if(play.used<128) play.used++;
            memmove(play.x+1,play.x,(play.used-1)*sizeof(int));
            memmove(play.y+1,play.y,(play.used-1)*sizeof(int));
            play.x[0]=x; play.y[0]=y;
        }
    }
    if(ci.hCursor!=cached || now-refreshed>200) {
        if(!read_shape(ci.hCursor,&shape)) {resetGesture(hwnd);return;}
        cached=ci.hCursor;
        refreshed=now;
    }
    memset(pixels,0,SURFACE*SURFACE*sizeof(*pixels));
    int more=active;
    if(format==2) {
        for(int i=0;i<=scene->count;i++) {
            if(i==scene->cursor && active) drawCursor(&shape,key);
            if(i<scene->count) {
                Effect e=effectAt(scene,i);
                more|=drawEffect(scene,&e,&play,now,x,y,pixels);
            }
        }
    } else if(active) drawCursor(&shape,NULL);
    if(!more) {resetGesture(hwnd);return;}
    POINT dst={x-CENTER,y-CENTER},origin={0,0};
    SIZE size={SURFACE,SURFACE};
    BLENDFUNCTION blendMode={AC_SRC_OVER,0,255,AC_SRC_ALPHA};
    if(!UpdateLayeredWindow(hwnd,NULL,&dst,&size,canvas,&origin,0,&blendMode,ULW_ALPHA))
        resetGesture(hwnd);
    else if(!IsWindowVisible(hwnd)) ShowWindow(hwnd,SW_SHOWNOACTIVATE);
}

static LRESULT CALLBACK handler(HWND hwnd,UINT msg,WPARAM w,LPARAM l) {
    switch(msg) {
    case WM_NCHITTEST: return HTTRANSPARENT;
    case WM_MOUSEACTIVATE: return MA_NOACTIVATE;
    case RELOAD: return reload(hwnd);
    case RESET_GESTURE: resetGesture(hwnd); return 0;
    case WM_INPUT: {
        RAWINPUT input;
        UINT bytes=sizeof input;
        if(feedbackEnabled && GetRawInputData((HRAWINPUT)l,RID_INPUT,&input,&bytes,sizeof(RAWINPUTHEADER))==sizeof input &&
           input.header.dwType==RIM_TYPEMOUSE) {
            USHORT f=input.data.mouse.usButtonFlags;
            int old=buttons;
            if(f&RI_MOUSE_LEFT_BUTTON_DOWN) buttons|=1;
            if(f&RI_MOUSE_RIGHT_BUTTON_DOWN) buttons|=2;
            if(f&RI_MOUSE_LEFT_BUTTON_UP) buttons&=~1;
            if(f&RI_MOUSE_RIGHT_BUTTON_UP) buttons&=~2;
            if(old!=buttons) {SetTimer(hwnd,1,16,NULL);tick(hwnd);}
        }
        break; // DefWindowProc must perform Raw Input cleanup.
    }
    case WM_TIMER: tick(hwnd); return 0;
    case WM_DESTROY: KillTimer(hwnd,1); PostQuitMessage(0); return 0;
    }
    return DefWindowProcW(hwnd,msg,w,l);
}
