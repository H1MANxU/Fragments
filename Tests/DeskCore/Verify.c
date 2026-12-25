#include "DeskCore.h"
#include <assert.h>
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#define near(x,y) (fabs((x)-(y))<1e-5)
int main(void) {
    FDGrid g={1200,800,160,100,10,8};
    FDRect base={300,200,600,400}, blocks[80]={{0,0,200,200}};
    for(int x=-1;x<=1;x++)for(int y=-1;y<=1;y++)for(int i=0;i<10000;i++) {
        double dx=(rand()%4000)-2000,dy=(rand()%4000)-2000;
        FDRect a=fd_drag(g,base,x,y,dx,dy,blocks,1);
        assert(a.x>=0 && a.y>=0 && a.x+a.w<=g.w && a.y+a.h<=g.h);
        assert(a.w>=g.minW && a.h>=g.minH);
        if (x<0)assert(near(a.x+a.w,900));
        if (x>0)assert(near(a.x,300));
        if (y<0)assert(near(a.y+a.h,600));
        if (y>0)assert(near(a.y,200));
        if (!x && !y)assert(near(a.w,600) && near(a.h,400));
    }
    assert(near(fd_drag(g,base,0,0,-85,0,blocks,1).x,210));
    assert(!fd_free(blocks[0],blocks,1,0));
    int n=1;
    while (n<80 && fd_place(g,&blocks[n],blocks,n)) {
        assert(fd_free(blocks[n],blocks,n,g.gap));
        assert(blocks[n].x+blocks[n].w<=1200 && blocks[n].y+blocks[n].h<=800);
        n++;
    }
    assert(n>25 && n<80);
    assert(fd_remaining(100,99.5,0)==1 && fd_remaining(100,102,10)==0);
    assert(fd_remaining(0,102,1500)==1500);
    assert(fd_minutes_since(0,1,1439)==2 && fd_minutes_since(6,55,420)==1435);
    for (int width=1024;width<=2560;width+=16) {
        for (int margin=0;margin<=45;margin++) {
            double w=width*(100-margin)/100.0;
            FDGrid music=fd_grid(w,680,182,92,8), gallery=fd_grid(w,680,80,80,8);
            FDRect left=fd_project(music,(FDRect){1,27.5,21,22});
            FDRect right=fd_project(gallery,(FDRect){23,2,76,69});
            assert(fd_free(left,&right,1,0));
            FDGrid small=fd_grid(w,680,132,102,8);
            FDRect status=fd_project(small,(FDRect){64,77,17,21});
            FDRect shortcuts=fd_project(small,(FDRect){82,77,17,21});
            assert(fd_free(status,&shortcuts,1,0));
        }
    }
    for (int now=0;now<1440;now++) for (int target=0;target<1440;target++) {
        int age=fd_minutes_since(now/60,now%60,target);
        assert(age>=0 && age<1440 && (age+target)%1440==now);
    }
    for (int elapsed=0;elapsed<=11000;elapsed++) {
        int seconds=fd_remaining(11800.25,1000.25+elapsed,0);
        assert(seconds==(elapsed<10800 ? 10800-elapsed : 0));
    }
    for (int m=-1;m<=1441;m++) for (int s=-1;s<=60;s++) {
        int total=m*60+s;
        int expected=(m>=0 && m<=1440 && s>=0 && s<=59 && total>=1 && total<=86400) ? total : 0;
        int duration=fd_focus_duration(m,s);
        assert(duration==expected);
        if (duration) {
            assert(fd_remaining(1000+duration,1000,0)==duration);
            assert(fd_remaining(1000+duration,1000+duration,0)==0);
        }
    }
    assert(fd_focus_duration(2147483647,59)==0);
    puts("PASS: 90,000 drags, snapping, collisions, placement, compact layouts, 2,073,600 clock pairs, timer expiry and 89,466 custom durations");
}
