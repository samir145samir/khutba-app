#include "small.h"
#include "tinyasr.h"
#include <math.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <zlib.h>

/// Half a minute has at most about a hundred.
enum { KS_WORDS = 400 };

struct ks_small {
    tinyasr_models *models;
    float *sound;     // cleaned copy of the piece
    int room;
    ks_word words[KS_WORDS];
    int count;
};

void ks_small_free(ks_small *e) {
    if (!e) return;
    if (e->models) tinyasr_free(e->models);
    free(e->sound);
    free(e);
}

/// The unpacked file. NULL: missing, cut off or damaged (gzip has a checksum).
static unsigned char *unpack(const char *path, size_t *size) {
    gzFile f = path ? gzopen(path, "rb") : NULL;
    if (!f) return NULL;
    size_t room = 48 << 20, used = 0;
    unsigned char *all = malloc(room);
    int k = 0;
    while (all && used < room && (k = gzread(f, all + used, (unsigned)(room - used < (1 << 20) ? room - used : 1 << 20))) > 0) used += (size_t)k;
    const bool whole = gzclose(f) == Z_OK && k == 0 && used > 0;
    if (!whole) { free(all); return NULL; }
    *size = used;
    return all;
}

ks_small *ks_small_load(const char *model, const char *pauses, int threads, char *err, int errlen) {
    ks_small *e = calloc(1, sizeof *e);
    if (!e) return NULL;
    char why[128] = "";
    size_t n = 0, k = 0;
    unsigned char *a = unpack(model, &n), *b = unpack(pauses, &k);
    if (!a || !b) snprintf(why, sizeof why, a ? "pause model file" : "model file");
    else e->models = tinyasr_load(a, n, b, k, why, sizeof why);
    free(a);
    free(b);
    if (!e->models) {
        if (err && errlen > 0) snprintf(err, (size_t)errlen, "%s", why);
        ks_small_free(e);
        return NULL;
    }
    tinyasr_set_threads(e->models, threads < 1 ? 1 : (uint32_t)threads);
    return e;
}

/// Adds the words of [{"text":"…","start":…},…] with spaces between them.
/// Only ever a whole word: what does not fit is left out. Returns the length.
static int add_words(ks_small *e, const char *json, char *out, int used, int outlen) {
    static const char key[] = "{\"text\":\"";
    while ((json = strstr(json, key))) {
        json += sizeof key - 1;
        const int begin = used;
        bool fits = used + 2 < outlen;
        if (fits && used) out[used++] = ' ';
        for (; *json && *json != '"'; json++) {
            char c = *json;
            if (c == '\\' && json[1]) {
                c = *++json;
                if (c == 'n') c = ' ';
                else if (c == 'u') { c = ' '; for (int i = 0; i < 4 && json[1]; i++) json++; }   // only control characters
            }
            if (used + 1 < outlen) out[used++] = c; else fits = false;
        }
        if (!fits) used = begin;
        out[used] = 0;
        if (!fits) break;
        const char *start = strstr(json, "\"start\":"), *end = strstr(json, "\"end\":");
        if (start && end && e->count < KS_WORDS) e->words[e->count++] = (ks_word){ strtof(start + 8, NULL), strtof(end + 6, NULL), used };
    }
    return used;
}

int ks_small_words(const ks_small *e, const ks_word **words) {
    if (words) *words = e ? e->words : NULL;
    return e ? e->count : 0;
}

int ks_small_transcribe(ks_small *e, const float *pcm, int n, const char *lang,
                        char *out, int outlen, float *sure, int *tokens) {
    if (sure) *sure = 0;
    if (tokens) *tokens = 0;
    if (!e || !out || outlen < 8) return -1;
    out[0] = 0;
    e->count = 0;
    if (!pcm || n < 1600) return 0;          // under a tenth of a second there is nothing to hear
    if (n > 16000 * 30) n = 16000 * 30;
    if (n > e->room) {
        float *bigger = realloc(e->sound, sizeof(float) * (size_t)n);
        if (!bigger) return -2;
        e->sound = bigger; e->room = n;
    }
    bool any = false;
    for (int i = 0; i < n; i++) {
        float x = pcm[i];
        e->sound[i] = isfinite(x) ? (x > 1 ? 1 : x < -1 ? -1 : x) : 0;
        any |= e->sound[i] != 0;
    }
    if (!any) return 0;                      // digital silence: the microphone was muted

    tinyasr_file *f = tinyasr_file_new(e->models, lang, 0, NULL, 0);
    if (!f) return -3;
    int used = 0;
    const char *words;
    // Second by second, as in all measurements (backend/lab): given all at
    // once, it cuts a few pieces differently.
    for (int i = 0; i < n; i += 16000) {
        tinyasr_file_push(f, e->sound + i, (size_t)(n - i < 16000 ? n - i : 16000));
        while ((words = tinyasr_file_next(f))) used = add_words(e, words, out, used, outlen);
    }
    tinyasr_file_finish(f);
    while ((words = tinyasr_file_next(f))) used = add_words(e, words, out, used, outlen);
    uint32_t count = 0;
    const float mean = tinyasr_file_sure(f, &count);
    tinyasr_file_free(f);
    if (tokens) *tokens = (int)count;
    if (sure) *sure = mean;
    return 0;
}
