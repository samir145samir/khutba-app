#include "translate.h"
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#if __has_include(<llama/llama.h>)
#include <llama/llama.h>
#else
#include "llama.h"
#endif

#define CTX 1536      // the longest request of 285 real ones was about 410 tokens, the longest answer 160
#define BATCH 512

struct kt_engine {
    struct llama_model *model;
    struct llama_context *ctx;
    struct llama_batch_ext *batch;
    struct llama_sampler *pick;
};

static double now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return (double)t.tv_sec + (double)t.tv_nsec / 1e9; }

void kt_free(kt_engine *e) {
    if (!e) return;
    if (e->pick) llama_sampler_free(e->pick);
    if (e->batch) llama_batch_ext_free(e->batch);
    if (e->ctx) llama_free(e->ctx);
    if (e->model) llama_model_free(e->model);
    free(e);
}

kt_engine *kt_load(const char *model, int gpu_layers, int threads, char *err, int errlen) {
    llama_backend_init();
    kt_engine *e = calloc(1, sizeof *e);
    if (!e) return NULL;
    const char *why = NULL;
    struct llama_model_params mp = llama_model_default_params();
    ggml_backend_dev_t none[1] = { NULL };
    if (gpu_layers == 0) mp.devices = none;
    mp.n_gpu_layers = gpu_layers;
    e->model = llama_model_load_from_file(model, mp);
    if (!e->model) why = "model";
    if (!why) {
        struct llama_context_params cp = llama_context_default_params();
        cp.n_ctx = CTX; cp.n_batch = cp.n_ubatch = BATCH; cp.n_seq_max = 1;
        cp.n_threads = cp.n_threads_batch = threads < 1 ? 1 : threads;
        if (gpu_layers == 0) { cp.offload_kqv = false; cp.op_offload = false; }
        e->ctx = llama_init_from_model(e->model, cp);
        if (e->ctx) e->batch = llama_batch_ext_init(e->ctx);
        if (!e->batch) why = "context";
    }
    if (!why) {
        // As measured on 31 Dec 2026: always the likeliest word, repeats a little less likely.
        e->pick = llama_sampler_chain_init(llama_sampler_chain_default_params());
        llama_sampler_chain_add(e->pick, llama_sampler_init_penalties(llama_vocab_n_tokens(llama_model_get_vocab(e->model)), 64, 1.05f, 0, 0));
        llama_sampler_chain_add(e->pick, llama_sampler_init_greedy());
    }
    if (why) {
        if (err && errlen > 0) snprintf(err, (size_t)errlen, "%s", why);
        kt_free(e);
        return NULL;
    }
    return e;
}

/// Reads tokens; the words after the last one can be asked for.
static bool read_tokens(kt_engine *e, const llama_token *t, int n, llama_pos *past) {
    for (int from = 0; from < n; from += BATCH) {
        const int upto = from + BATCH < n ? from + BATCH : n;
        llama_batch_ext_clear(e->batch);
        for (int i = from; i < upto; i++) {
            const int at = llama_batch_ext_add_token(e->batch, 0, t[i]);
            if (at < 0 || !llama_batch_ext_set_pos(e->batch, at, past)) return false;
            if (i == n - 1 && !llama_batch_ext_set_output_logits(e->batch, at, true)) return false;
            (*past)++;
        }
        if (llama_process(e->ctx, LLAMA_PROCESS_TYPE_DECODE, e->batch) != 0) return false;
    }
    return true;
}

int kt_translate(kt_engine *e, const char *content, int max_tokens, char *out, int outlen, kt_times *times, kt_so_far so_far, void *who) {
    if (times) memset(times, 0, sizeof *times);
    if (!e || !content || !out || outlen < 8) return -1;
    out[0] = 0;
    const struct llama_vocab *vocab = llama_model_get_vocab(e->model);
    const size_t room = strlen(content) + 64;
    char *prompt = malloc(room);
    llama_token *t = malloc(sizeof *t * CTX);
    if (!prompt || !t) { free(prompt); free(t); return -2; }
    snprintf(prompt, room, "<|startoftext|>%s<|extra_0|>", content);
    int n = llama_tokenize(vocab, prompt, (int32_t)strlen(prompt), t, CTX, false, true);
    free(prompt);
    if (n <= 0 || n + 32 > CTX) { free(t); return -3; }

    llama_memory_clear(llama_get_memory(e->ctx), true);
    llama_sampler_reset(e->pick);
    for (int i = 0; i < n; i++) llama_sampler_accept(e->pick, t[i]);
    llama_pos past = 0;
    double begun = now();
    bool ok = read_tokens(e, t, n, &past);
    free(t);
    if (!ok) return -4;
    llama_synchronize(e->ctx);
    double read = now();
    int count = 0, used = 0, rc = 0;
    bool ended = false;
    while (count < max_tokens && past < CTX - 1) {
        llama_token next = llama_sampler_sample(e->pick, e->ctx, -1);   // also accepts it
        if (llama_vocab_is_eog(vocab, next)) { ended = true; break; }
        count++;
        char piece[128];
        const int k = llama_token_to_piece(vocab, next, piece, sizeof piece, 0, false);
        if (k > 0) {
            if (used + k >= outlen) break;
            memcpy(out + used, piece, (size_t)k); used += k; out[used] = 0;
            if (so_far) so_far(out, who);
        }
        if (!read_tokens(e, &next, 1, &past)) { rc = -5; break; }
    }
    if (times) *times = (kt_times){ n, count, read - begun, now() - read, !ended };
    return rc;
}
