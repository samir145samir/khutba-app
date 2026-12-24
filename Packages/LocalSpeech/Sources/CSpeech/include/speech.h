#ifndef KS_SPEECH_H
#define KS_SPEECH_H
#ifdef __cplusplus
extern "C" {
#endif

/// Speech recognition with Cohere Transcribe 2 on the CPU. (iOS stops work on
/// the graphics chip as soon as the screen is locked.) Not thread-safe.
typedef struct ks_engine ks_engine;

ks_engine *ks_load(const char *model, const char *mmproj, int threads, char *err, int errlen);

/// 16 kHz mono. lang: "ar" ...; empty = detected. 0 = ok.
/// sure: mean log-probability of the words (0 = certain; -99 = the model got
/// stuck in a loop); tokens: how many (may be 1 with an empty text).
int ks_transcribe(ks_engine *e, const float *pcm, int n, const char *lang,
                  char *out, int outlen, float *sure, int *tokens);

void ks_free(ks_engine *e);

#ifdef __cplusplus
}
#endif
#endif
