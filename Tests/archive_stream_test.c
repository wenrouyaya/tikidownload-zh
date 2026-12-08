#include <stdio.h>
#include <stdint.h>
#include <string.h>
#include <stdlib.h>
#include "../TikiDownload/ArchiveBridge.h"
static int progress_cb(void *ctx, uint64_t bytes, int entries) {
    (void)ctx; (void)bytes; (void)entries; return 1;
}
int main(int argc, char **argv) {
    if (argc < 3) { fprintf(stderr,"usage: %s output_dir part1 part2 [part... ]\n",argv[0]); return 2; }
    const char **paths=(const char **)calloc((size_t)argc-1,sizeof(char *));
    if (!paths) return 3;
    for (int i=2;i<argc;i++) paths[i-2]=argv[i];
    paths[argc-2]=NULL;
    char error[2048]={0};
    int rc=td_extract(paths,argv[1],"",progress_cb,NULL,error,sizeof(error));
    free(paths);
    if (rc!=0) { fprintf(stderr,"extract failed: %s\n",error); return 1; }
    puts("archive stream test passed");
    return 0;
}
