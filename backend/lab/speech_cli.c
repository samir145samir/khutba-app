// Runs the app's own recognition (Packages/LocalSpeech) on Linux.
//   speech_cli model.gguf mmproj.gguf threads lang < list of files with raw 16 kHz floats
// Prints per file: seconds of sound, seconds needed, sure, tokens, text.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include "speech.h"
static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec + t.tv_nsec / 1e9; }
int main(int c, char **v) {
    if (c < 5) return 2;
    char err[64] = "", name[1024]; static char out[8192];
    ks_engine *e = ks_load(v[1], v[2], atoi(v[3]), err, sizeof err);
    if (!e) { fprintf(stderr, "load: %s\n", err); return 1; }
    while (fgets(name, sizeof name, stdin)) {
        name[strcspn(name, "\n")] = 0;
        FILE *f = fopen(name, "rb"); if (!f) continue;
        fseek(f, 0, SEEK_END); long n = ftell(f) / 4; rewind(f);
        float *x = malloc((size_t)n * 4 + 4); n = (long)fread(x, 4, (size_t)n, f); fclose(f);
        float sure; int tokens; double t = now();
        int rc = ks_transcribe(e, x, (int)n, v[4], out, sizeof out, &sure, &tokens);
        for (char *p = out; *p; p++) if (*p == '\n' || *p == '\t') *p = ' ';
        printf("%s\t%d\t%.2f\t%.2f\t%.3f\t%d\t%s\n", name, rc, n / 16000.0, now() - t, sure, tokens, out); fflush(stdout); free(x);
    }
    ks_free(e); return 0;
}
