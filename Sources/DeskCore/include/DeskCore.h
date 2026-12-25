#ifndef DESK_CORE_H
#define DESK_CORE_H
#include <stdint.h>

typedef struct { double x, y, w, h; } FDRect;
typedef struct { double w, h, minW, minH, gap, snap; } FDGrid;
FDGrid fd_grid(double width, double height, double minWidth, double minHeight, double snap);
FDRect fd_project(FDGrid grid, FDRect percentages);
FDRect fd_drag(FDGrid grid, FDRect base, int hx, int hy, double dx, double dy,
               const FDRect *neighbors, int count);
int fd_free(FDRect box, const FDRect *neighbors, int count, double gap);
int fd_place(FDGrid grid, FDRect *box, const FDRect *neighbors, int count);
int fd_minutes_since(int hour, int minute, int target);
int fd_remaining(double deadline, double now, int paused);
int fd_focus_duration(int minutes, int seconds);
typedef struct { uint64_t active, idle; double memory; int battery; } FDSample;
FDSample fd_sample(void);
#endif
