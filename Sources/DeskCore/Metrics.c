#include "DeskCore.h"
#ifdef __APPLE__
#include <mach/mach.h>
#include <IOKit/ps/IOPowerSources.h>
#include <IOKit/ps/IOPSKeys.h>
#include <sys/sysctl.h>
static int battery_percent(void) {
    int result=-1;
    CFTypeRef info=IOPSCopyPowerSourcesInfo();
    if (!info) return result;
    CFArrayRef list=IOPSCopyPowerSourcesList(info);
    if (list) {
        for (CFIndex i=0;i<CFArrayGetCount(list);i++) {
            CFDictionaryRef d=IOPSGetPowerSourceDescription(info,CFArrayGetValueAtIndex(list,i));
            if (!d) continue;
            CFNumberRef cur=CFDictionaryGetValue(d,CFSTR("Current Capacity"));
            CFNumberRef cap=CFDictionaryGetValue(d,CFSTR("Max Capacity"));
            int current=0,max=0;
            if (cur && cap && CFNumberGetValue(cur,kCFNumberIntType,&current) &&
                CFNumberGetValue(cap,kCFNumberIntType,&max) && max>0) {
                result=100*current/max;
                break;
            }
        }
        CFRelease(list);
    }
    CFRelease(info);
    return result;
}
#endif
FDSample fd_sample(void) {
    FDSample r={0,0,0,-1};
#ifdef __APPLE__
    mach_port_t host=mach_host_self();
    host_cpu_load_info_data_t cpu;
    mach_msg_type_number_t count=HOST_CPU_LOAD_INFO_COUNT;
    if (host_statistics(host,HOST_CPU_LOAD_INFO,(host_info_t)&cpu,&count)==KERN_SUCCESS) {
        r.active=(uint64_t)cpu.cpu_ticks[CPU_STATE_USER]+cpu.cpu_ticks[CPU_STATE_SYSTEM]+cpu.cpu_ticks[CPU_STATE_NICE];
        r.idle=cpu.cpu_ticks[CPU_STATE_IDLE];
    }
    vm_statistics64_data_t vm;
    count=HOST_VM_INFO64_COUNT;
    uint64_t ram=0;
    size_t size=sizeof(ram);
    if (host_statistics64(host,HOST_VM_INFO64,(host_info64_t)&vm,&count)==KERN_SUCCESS &&
        !sysctlbyname("hw.memsize",&ram,&size,NULL,0) && ram) {
        r.memory=100.0*((double)vm.active_count+vm.wire_count+vm.compressor_page_count)*vm_page_size/ram;
    }
    mach_port_deallocate(mach_task_self(),host);
    r.battery=battery_percent();
#endif
    return r;
}
