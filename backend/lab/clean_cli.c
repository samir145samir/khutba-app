// Runs the app's own sound cleaning (Packages/LocalSpeech, clean.c) on Linux.
//   clean_cli offline_CleanMel_S_mask.ckpt keep < list of files with raw 16 kHz floats
// Writes FILE.clean next to each and prints seconds of sound and of work.
//   clang -O3 -fno-math-errno -I../../Packages/LocalSpeech/Sources/CSpeech/include clean_cli.c ../../Packages/LocalSpeech/Sources/CSpeech/clean.c -lm -lpthread
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include "clean.h"
int main(int c, char **v) {
    if (c < 3) return 2;
    char name[1024], to[1040];
    ks_cleaner *k = ks_clean_load(v[1]);
    if (!k) { fprintf(stderr, "load\n"); return 1; }
    while (fgets(name, sizeof name, stdin)) {
        name[strcspn(name, "\n")] = 0;
        FILE *f = fopen(name, "rb"); if (!f) continue;
        fseek(f, 0, SEEK_END); long n = ftell(f) / 4; rewind(f);
        float *x = malloc((size_t)n * 4 + 4); n = (long)fread(x, 4, (size_t)n, f); fclose(f);
        struct timespec a, b; clock_gettime(CLOCK_MONOTONIC, &a);
        int rc = ks_clean(k, x, (int)n, strtof(v[2], NULL));
        clock_gettime(CLOCK_MONOTONIC, &b);
        snprintf(to, sizeof to, "%s.clean", name);
        if ((f = fopen(to, "wb"))) { fwrite(x, 4, (size_t)n, f); fclose(f); }
        printf("%s\t%d\t%.2f\t%.2f\n", name, rc, (double)n / 16000, (double)(b.tv_sec - a.tv_sec) + (double)(b.tv_nsec - a.tv_nsec) / 1e9); fflush(stdout);
        free(x);
    }
    ks_clean_free(k); return 0;
}
