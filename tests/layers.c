// Exercise the same bounded scene decoder and compositing paths on Linux CI.
#include <assert.h>
#include <stdlib.h>
#include "../platforms/windows/src/layers.h"

int main(void) {
    static Scene scene;
    static uint32_t pixels[SURFACE*SURFACE];
    size_t length=fread(&scene,1,sizeof scene,stdin);
    assert(validScene(&scene,length) && !validScene(&scene,length-1));
    Playhead play={.branch=1,.used=2,.x={10,13},.y={10,18}};
    for(int i=0;i<scene.count;i++){
        Effect e=effectAt(&scene,i);
        memset(pixels,0,sizeof pixels);
        assert(drawEffect(&scene,&e,&play,e.delay+e.duration/2,10,10,pixels));
        int painted=0;
        for(int j=0;j<SURFACE*SURFACE;j++){
            unsigned v=pixels[j];
            if(v)painted++;
            assert((v&255)<=(v>>24) && ((v>>8)&255)<=(v>>24) && ((v>>16)&255)<=(v>>24));
        }
        assert(painted>0);
        assert(!drawEffect(&scene,&e,&play,e.delay+e.duration,10,10,pixels));
    }
    scene.count=255;
    assert(!validScene(&scene,length));
    return 0;
}
