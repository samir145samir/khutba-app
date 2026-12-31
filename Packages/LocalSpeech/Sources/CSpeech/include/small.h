#ifndef KS_SMALL_H
#define KS_SMALL_H
#ifdef __cplusplus
extern "C" {
#endif

/// Speech recognition with TinyASR (Turkish): 33 MB of files, about 110 MB of
/// memory. The same rules as in speech.h. Not thread-safe.
typedef struct ks_small ks_small;

/// Both files as they are loaded (.gz).
ks_small *ks_small_load(const char *model, const char *pauses, int threads, char *err, int errlen);

/// 16 kHz mono, one piece of speech. lang: "tr". 0 = ok.
/// sure: mean log-probability of the words (0 = certain); tokens: how many.
int ks_small_transcribe(ks_small *e, const float *pcm, int n, const char *lang,
                        char *out, int outlen, float *sure, int *tokens);

/// One word of the piece transcribed last: when it was said (seconds), and
/// where it ends in the text (bytes).
typedef struct { float start, end; int upto; } ks_word;
/// How many there are. They stay until the next piece.
int ks_small_words(const ks_small *e, const ks_word **words);

void ks_small_free(ks_small *e);

#ifdef __cplusplus
}
#endif
#endif
