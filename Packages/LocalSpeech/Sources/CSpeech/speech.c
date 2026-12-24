#include "speech.h"
#include <math.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#if __has_include(<llama/llama.h>)
#include <llama/llama.h>
#include <llama/mtmd.h>
#include <llama/mtmd-helper.h>
#else
#include "llama.h"
#include "mtmd.h"
#include "mtmd-helper.h"
#endif

#define CTX 1024      // 22 s of sound and its text need less than half
#define MAX_TOKENS 320

struct ks_engine {
    struct llama_model *model;
    struct llama_context *ctx;
    mtmd_context *media;
    float *sound;     // cleaned copy of the piece
    int room;
};

static void quiet(enum ggml_log_level level, const char *text, void *data) { (void)level; (void)text; (void)data; }

void ks_free(ks_engine *e) {
    if (!e) return;
    if (e->media) mtmd_free(e->media);
    if (e->ctx) llama_free(e->ctx);
    if (e->model) llama_model_free(e->model);
    free(e->sound);
    free(e);
}

ks_engine *ks_load(const char *model, const char *mmproj, int threads, char *err, int errlen) {
    static bool ready = false;
    if (!ready) { llama_log_set(quiet, NULL); mtmd_helper_log_set(quiet, NULL); llama_backend_init(); ready = true; }
    const char *why = NULL;
    ks_engine *e = calloc(1, sizeof *e);
    if (!e) return NULL;

    struct llama_model_params mp = llama_model_default_params();
    ggml_backend_dev_t none[1] = { NULL };
    mp.devices = none;
    mp.n_gpu_layers = 0;
    e->model = llama_model_load_from_file(model, mp);
    if (!e->model) why = "model";

    if (!why) {
        struct llama_context_params cp = llama_context_default_params();
        cp.n_ctx = CTX; cp.n_batch = CTX; cp.n_ubatch = CTX; cp.n_seq_max = 1;
        cp.n_threads = cp.n_threads_batch = threads;
        cp.offload_kqv = false; cp.op_offload = false;
        e->ctx = llama_init_from_model(e->model, cp);
        if (!e->ctx) why = "context";
    }
    if (!why) {
        struct mtmd_context_params p = mtmd_context_params_default();
        p.use_gpu = false; p.n_threads = threads; p.print_timings = false; p.warmup = false;
        e->media = mtmd_init_from_file(mmproj, e->model, p);
        if (!e->media) why = "sound model";
        else if (!mtmd_support_audio(e->media) || mtmd_get_audio_sample_rate(e->media) != 16000) why = "wrong sound model";
    }
    if (why) {
        if (err && errlen > 0) snprintf(err, (size_t)errlen, "%s", why);
        ks_free(e);
        return NULL;
    }
    return e;
}

/// Cuts after the last whole character.
static void whole_utf8(char *s) {
    size_t n = strlen(s), i = n;
    while (i > 0 && ((unsigned char)s[i - 1] & 0xC0) == 0x80) i--;
    if (i == 0) { if (n) s[0] = 0; return; }
    unsigned char c = (unsigned char)s[i - 1];
    size_t need = c < 0x80 ? 1 : c >= 0xF0 ? 4 : c >= 0xE0 ? 3 : 2;
    if (n - (i - 1) < need) s[i - 1] = 0;
}

/// The same few words again and again: the model is stuck.
static bool stuck(const llama_token *t, int n) {
    for (int len = 1; len <= 12; len++) {
        int times = len == 1 ? 8 : 4;
        if (n < len * times) continue;
        bool same = true;
        for (int i = n - len * times; same && i < n - len; i++) same = t[i] == t[i + len];
        if (same) return true;
    }
    return false;
}

int ks_transcribe(ks_engine *e, const float *pcm, int n, const char *lang,
                  char *out, int outlen, float *sure, int *tokens) {
    if (sure) *sure = 0;
    if (tokens) *tokens = 0;
    if (!e || !out || outlen < 8) return -1;
    out[0] = 0;
    if (!pcm || n < 1600) return 0;          // under a tenth of a second there is nothing to hear
    if (n > 16000 * 30) n = 16000 * 30;
    if (n > e->room) {
        float *bigger = realloc(e->sound, sizeof(float) * (size_t)n);
        if (!bigger) return -2;
        e->sound = bigger; e->room = n;
    }
    for (int i = 0; i < n; i++) { float x = pcm[i]; e->sound[i] = isfinite(x) ? (x > 1 ? 1 : x < -1 ? -1 : x) : 0; }

    char prompt[256];
    snprintf(prompt, sizeof prompt, "%s<|startofcontext|><|startoftranscript|><|pnc|><|verbatim|><|%.8s|>",
             mtmd_default_marker(), lang && *lang ? lang : "unklang");
    int rc = 0;
    mtmd_bitmap *sound = mtmd_bitmap_init_from_audio((size_t)n, e->sound);
    mtmd_input_chunks *chunks = mtmd_input_chunks_init();
    const mtmd_bitmap *list[1] = { sound };
    struct mtmd_input_text text = { prompt, strlen(prompt), true, true };
    llama_pos past = 0;
    llama_memory_clear(llama_get_memory(e->ctx), true);
    if (!sound || !chunks || mtmd_tokenize(e->media, chunks, &text, list, 1) != 0) rc = -3;
    else if (mtmd_helper_eval_chunks(e->media, e->ctx, chunks, 0, 0, CTX, true, &past) != 0) rc = -4;
    if (chunks) mtmd_input_chunks_free(chunks);
    if (sound) mtmd_bitmap_free(sound);
    if (rc) return rc;

    const struct llama_vocab *vocab = llama_model_get_vocab(e->model);
    const int words = llama_vocab_n_tokens(vocab);
    llama_token said[MAX_TOKENS];
    int count = 0, used = 0;
    double sum = 0;
    while (count < MAX_TOKENS && past < CTX - 1) {
        const float *l = llama_get_logits_ith(e->ctx, -1);
        if (!l) { rc = -5; break; }
        int best = 0;
        for (int i = 1; i < words; i++) if (l[i] > l[best]) best = i;
        double z = 0;
        for (int i = 0; i < words; i++) z += exp((double)l[i] - l[best]);
        if (llama_vocab_is_eog(vocab, best)) break;
        sum -= log(z);
        said[count++] = best;
        char piece[128];
        int k = llama_token_to_piece(vocab, best, piece, sizeof piece, 0, false);
        if (k > 0) {
            if (used + k >= outlen) break;
            memcpy(out + used, piece, (size_t)k); used += k; out[used] = 0;
        }
        if (stuck(said, count)) break;
        llama_token next = best;
        if (llama_decode(e->ctx, llama_batch_get_one(&next, 1)) != 0) { rc = -6; break; }
        past++;
    }
    whole_utf8(out);
    if (tokens) *tokens = count;
    if (sure && count) *sure = (float)(sum / count);
    return rc;
}
