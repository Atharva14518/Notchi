// macOS public libproc API; read a process's resource counters without task-port access.
#include <libproc.h>
#include <sys/resource.h>
#include <stdio.h>
#include <stdlib.h>
int main(int argc, char **argv) {
    if (argc != 2) return 2;
    struct rusage_info_v4 info = {0};
    if (proc_pid_rusage(atoi(argv[1]), RUSAGE_INFO_V4, (rusage_info_t *)&info) != 0) return 1;
    printf("{\"physicalFootprintMiB\": %.2f, \"residentSizeMiB\": %.2f}\n",
           info.ri_phys_footprint / 1048576.0, info.ri_resident_size / 1048576.0);
    return 0;
}
