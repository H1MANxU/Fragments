#include "DeskCore.h"
#include <math.h>

static double clamp(double v, double lo, double hi) {
    return fmax(lo,fmin(v,hi));
}

// Compact layouts keep the same proportions below the design canvas size.
// Use one sizing rule in the editor, the desktop and collision checks.
FDGrid fd_grid(double width, double height, double minWidth, double minHeight, double snap) {
    double sx = fmin(1, width / 900.0);
    double sy = fmin(1, height / 640.0);
    return (FDGrid){width, height, minWidth*sx, minHeight*sy, 10, snap};
}

FDRect fd_project(FDGrid g, FDRect percentages) {
    double w = clamp(percentages.w*g.w/100, g.minW, g.w);
    double h = clamp(percentages.h*g.h/100, g.minH, g.h);
    return (FDRect){clamp(percentages.x*g.w/100, 0, g.w-w),
                    clamp(percentages.y*g.h/100, 0, g.h-h), w, h};
}

// A negative handle moves the near edge. An untouched axis must never snap.
static void axis(double *a, double *length, int handle, int move, double delta,
                 double limit, double minimum, double gap, double snap,
                 const FDRect *others, int count, int vertical) {
    if (!move && !handle) return;
    double n = clamp(*length, fmin(limit,minimum), limit);
    double origin = clamp(*a,0,limit-n);
    double fixed = handle < 0 ? origin+n : origin;
    double start = handle > 0 ? origin+n : origin;
    double p = start+delta, shift = 0, best = snap;
    for (int i = -1; i < count; ++i) {
        double low = i < 0 ? 0 : vertical ? others[i].y : others[i].x;
        double high = i < 0 ? limit : low+(vertical ? others[i].h : others[i].w);
        double stops[] = {low,high,low-gap,high+gap};
        for (int j = 0; j < (i < 0 ? 2 : 4); ++j) {
            double d = stops[j]-p;
            if (fabs(d) < best) { best=fabs(d); shift=d; }
            if (move && fabs(d-n) < best) { best=fabs(d-n); shift=d-n; }
        }
    }
    p += shift;
    minimum = fmin(limit,minimum);
    if (move) { *a=clamp(p,0,limit-n); *length=n; }
    else if (handle < 0) { *a=clamp(p,0,fixed-minimum); *length=fixed-*a; }
    else { *a=fixed; *length=clamp(p-fixed,minimum,limit-fixed); }
}

FDRect fd_drag(FDGrid g, FDRect b, int hx, int hy, double dx, double dy,
               const FDRect *others, int count) {
    int move = !hx && !hy;
    axis(&b.x,&b.w,hx,move,dx,g.w,g.minW,g.gap,g.snap,others,count,0);
    axis(&b.y,&b.h,hy,move,dy,g.h,g.minH,g.gap,g.snap,others,count,1);
    return b;
}

int fd_free(FDRect a, const FDRect *others, int count, double gap) {
    const double e=0.0001;
    for (int i=0;i<count;++i) {
        FDRect b=others[i];
        if (a.x+a.w+gap>b.x+e && b.x+b.w+gap>a.x+e &&
            a.y+a.h+gap>b.y+e && b.y+b.h+gap>a.y+e) return 0;
    }
    return 1;
}

// First fit at the boundary or the end of an occupied interval. Try minimum size last.
int fd_place(FDGrid g, FDRect *box, const FDRect *others, int count) {
    FDRect probe = *box;
    for (int attempt=0;attempt<2;++attempt) {
        probe.w=fmax(g.minW,attempt ? g.minW : box->w);
        probe.h=fmax(g.minH,attempt ? g.minH : box->h);
        for (int row=-1;row<count;++row) {
            probe.y=row<0 ? 0 : others[row].y+others[row].h+g.gap;
            if (probe.y+probe.h>g.h+0.0001) continue;
            for (int col=-1;col<count;++col) {
                probe.x=col<0 ? 0 : others[col].x+others[col].w+g.gap;
                if (probe.x+probe.w<=g.w+0.0001 && fd_free(probe,others,count,g.gap)) {
                    *box=probe;
                    return 1;
                }
            }
        }
    }
    return 0;
}

int fd_minutes_since(int hour, int minute, int target) {
    return (1440 + hour*60 + minute - target)%1440;
}

int fd_focus_duration(int minutes, int seconds) {
    if (minutes < 0 || minutes > 1440 || seconds < 0 || seconds > 59) return 0;
    int total = minutes * 60 + seconds;
    return total >= 1 && total <= 86400 ? total : 0;
}

int fd_remaining(double deadline, double now, int paused) {
    return deadline>0 ? (int)clamp(ceil(deadline-now),0,86400) : paused;
}
