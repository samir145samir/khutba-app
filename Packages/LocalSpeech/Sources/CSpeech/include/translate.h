#ifndef KT_TRANSLATE_H
#define KT_TRANSLATE_H
#ifdef __cplusplus
extern "C" {
#endif

/// Translation with Hy-MT3-7B on the graphics chip. Private test build only,
/// never on main. Only while the app is on the screen. Not thread-safe.
typedef struct kt_engine kt_engine;

typedef struct {
    int prompt_tokens, tokens;       // read, written
    double prompt_seconds, seconds;  // reading, writing
    int cut;                         // 1: stopped at the limit, not at the end
} kt_times;

/// gpu_layers: 99 = all, 0 = processor only.
kt_engine *kt_load(const char *model, int gpu_layers, int threads, char *err, int errlen);
/// Everything written so far, after each word. May end in the middle of a letter.
typedef void (*kt_so_far)(const char *text, void *who);
/// content: the request as one message. so_far: NULL = not wanted. 0 = ok.
int kt_translate(kt_engine *e, const char *content, int max_tokens, char *out, int outlen, kt_times *times, kt_so_far so_far, void *who);
void kt_free(kt_engine *e);

#ifdef __cplusplus
}
#endif
#endif
