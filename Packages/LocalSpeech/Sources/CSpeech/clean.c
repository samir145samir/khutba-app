#include "clean.h"
#include "clean_weights.h"
#include <math.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifdef __APPLE__
#include <Accelerate/Accelerate.h>
#endif

// CleanMel S (Westlake University, github.com/Audio-WestlakeU/CleanMel) in plain C.
// It looks at the whole piece: along the frequencies in each frame, then along
// the time in both directions (Mamba). It gives a mask for 80 mel bands, which
// is put back onto the spectrum of the sound itself. Nothing is made up: a mask
// can only make parts of the sound quieter.

// Lets the compiler add up in any order (several numbers at once).
#ifdef __clang__
#pragma clang fp reassociate(on) contract(fast)
#endif

enum { N = 512, HOP = 128, FR = 257, MEL = 80, H = 96, D = 192, S = 16, R = 6, LAYERS = 8, GROUPS = 8, FILE_SIZE = 10101704 };
enum { BLOCK = 65 };   // frequencies of the first layer at a time: all at once would take 270 MB

enum { N1W, N1B, C1W, C1B, P1, NFW, NFB, SQW, SQB, FUW, FUB, UNW, UNB, N2W, N2B, C2W, C2B, P2, NMW, NMB, MAMBA };
enum { INW, CVW, CVB, XPW, DTW, DTB, ALOG, DD, OUW, PER };

struct ks_cleaner {
    char *file;
    float a[LAYERS][2][D * S];      // -exp(A_log)
    // Turned around, so that the result of each step lies in one row.
    float in[LAYERS][2][D * 2 * H], xp[LAYERS][2][D * (R + 2 * S)], dt[LAYERS][2][R * D], ou[LAYERS][2][D * H];
    float cv[LAYERS][2][GROUPS * 5 * (H / GROUPS) * (H / GROUPS)];   // [group, place, in, out]
    float un[FR][MEL];              // mask of the mel bands -> mask of the frequencies
    float window[N], cs[N / 2], sn[N / 2];
};

static const float *w(const ks_cleaner *c, int at) { return (const float *)(const void *)(c->file + at); }

/// y[m,n] = x[m,k] * b[k,n]
static void mul(int m, int k, int n, const float *restrict x, const float *restrict b, float *restrict y) {
#ifdef __APPLE__
    cblas_sgemm(CblasRowMajor, CblasNoTrans, CblasNoTrans, m, n, k, 1, x, k, b, n, 0, y, n);
#else
    for (int i = 0; i < m; i++) {
        float *restrict o = y + (size_t)i * n;
        memset(o, 0, sizeof(float) * (size_t)n);
        const float *v = x + (size_t)i * k;
        int j = 0;
        for (; j + 4 <= k; j += 4) {
            const float *p = b + (size_t)j * n, *q = p + n, *r = q + n, *t = r + n;
            for (int l = 0; l < n; l++) o[l] += v[j] * p[l] + v[j + 1] * q[l] + v[j + 2] * r[l] + v[j + 3] * t[l];
        }
        for (; j < k; j++) for (int l = 0; l < n; l++) o[l] += v[j] * b[(size_t)j * n + l];
    }
#endif
}

/// e^x, good to about seven digits; vectorised by the compiler.
static inline float fexp(float x) {
    x = fminf(fmaxf(x, -87.f), 87.f);
    const int q = (int)(x * 1.44269504f + 126.5f) - 126;   // no branch: rounds to the nearest
    const float r = (x - q * .693145752f) - q * 1.42860677e-6f;
    const float e = 1 + r * (1 + r * (.5f + r * (.166666667f + r * (.0416666667f + r * (.00833333333f + r * .00138888889f)))));
    union { int i; float f; } z = { (q + 127) << 23 };
    return e * z.f;
}
/// ln(1 + e^x)
static inline float softplus(float x) {
    const float e = fexp(x);
    union { float f; int i; } u = { 1 + e };
    const int q = (u.i - 0x3f3504f3) >> 23;
    u.i -= q << 23;
    const float m = u.f - 1, z = m * m;
    const float l = m - .5f * z + m * z * (.33333331174f + m * (-.24999993993f + m * (.20000714765f + m * (-.16668057665f + m * (.14249322787f + m * (-.12420140846f + m * (.11676998740f + m * (-.11514610310f + m * .070376836292f)))))))) + q * .69314718f;
    return e < .01f ? e * (1 - e * (.5f - e * .33333333f)) : x > 20 ? x : l;
}
static inline float silu(float x) { return x / (1 + fexp(-x)); }

static void norm(const float *x, const float *g, const float *b, float *y) {
    float mean = 0, var = 0;
    for (int i = 0; i < H; i++) mean += x[i];
    mean /= H;
    for (int i = 0; i < H; i++) var += (x[i] - mean) * (x[i] - mean);
    const float k = 1 / sqrtf(var / H + 1e-5f);
    for (int i = 0; i < H; i++) y[i] = (x[i] - mean) * k * g[i] + b[i];
}

/// Convolution along the frequencies of one frame, x[F,H], added to x.
static void fconv(const ks_cleaner *c, const int *at, const float *kw, int F, float *restrict x, float *restrict t, float *restrict y) {
    const float *kb = w(c, at[3]), *p = w(c, at[4]);
    enum { G = H / GROUPS };
    memset(t, 0, sizeof(float) * H * 2);
    memset(t + (F + 2) * H, 0, sizeof(float) * H * 2);
    for (int f = 0; f < F; f++) norm(x + f * H, w(c, at[0]), w(c, at[1]), t + (f + 2) * H);
    for (int f = 0; f < F; f++) for (int g = 0; g < GROUPS; g++) {
        float o[G];
        for (int i = 0; i < G; i++) o[i] = kb[g * G + i];
        for (int l = 0; l < 5; l++) {
            const float *q = t + (f + l) * H + g * G, *k = kw + (g * 5 + l) * G * G;
            for (int j = 0; j < G; j++) for (int i = 0; i < G; i++) o[i] += q[j] * k[j * G + i];
        }
        for (int i = 0; i < G; i++) y[f * H + g * G + i] = o[i];
    }
    for (int f = 0; f < F; f++) for (int h = 0; h < H; h++) { const float v = y[f * H + h]; x[f * H + h] += v > 0 ? v : p[h] * v; }
}

/// Everything that stays within one frame, x[F,H]. t, y: room for (F + 4) * H.
static void across(const ks_cleaner *c, int layer, int F, float *x, float *t, float *y) {
    const int *at = AT[layer], Q = layer ? H : 8;
    fconv(c, at + N1W, c->cv[layer][0], F, x, t, y);
    // squeeze, one matrix over all frequencies for each channel, unsqueeze
    const float *sw = w(c, at[SQW]), *sb = w(c, at[SQB]), *fw = w(c, at[FUW]), *fb = w(c, at[FUB]), *uw = w(c, at[UNW]), *ub = w(c, at[UNB]);
    for (int f = 0; f < F; f++) {
        float u[H]; norm(x + f * H, w(c, at[NFW]), w(c, at[NFB]), u);
        for (int q = 0; q < Q; q++) { float s = sb[q]; for (int h = 0; h < H; h++) s += sw[q * H + h] * u[h]; t[q * F + f] = s; }
    }
    for (int i = 0; i < Q * F; i++) t[i] = silu(t[i]);
    for (int q = 0; q < Q; q++) for (int k = 0; k < F; k++) {
        float s = 0; const float *a = fw + (q * F + k) * F, *b = t + q * F;
        for (int g = 0; g < F; g++) s += a[g] * b[g];
        y[k * Q + q] = s + fb[q * F + k];
    }
    for (int f = 0; f < F; f++) {
        float u[H];
        for (int h = 0; h < H; h++) { float s = ub[h]; for (int q = 0; q < Q; q++) s += uw[h * Q + q] * y[f * Q + q]; u[h] = s; }
        for (int h = 0; h < H; h++) x[f * H + h] += silu(u[h]);
    }
    fconv(c, at + N2W, c->cv[layer][1], F, x, t, y);
}

typedef struct { float *nx, *uz, *u, *p, *o, *sum; } room;

/// One direction in time for one frequency, x[T,H]; adds to r->sum.
static void mamba(const ks_cleaner *c, int layer, int dir, int T, const room *r) {
    const int *at = AT[layer] + MAMBA + dir * PER;
    const float *cw = w(c, at[CVW]), *cb = w(c, at[CVB]), *db = w(c, at[DTB]), *dd = w(c, at[DD]), *A = c->a[layer][dir];
    mul(T, H, 2 * D, r->nx, c->in[layer][dir], r->uz);
    for (int t = 0; t < T; t++) {
        float *u = r->u + (size_t)t * D;
        for (int i = 0; i < D; i++) u[i] = cb[i];
        for (int l = 0; l < 4; l++) if (t - 3 + l >= 0) { const float *v = r->uz + (size_t)(t - 3 + l) * 2 * D; for (int i = 0; i < D; i++) u[i] += cw[i * 4 + l] * v[i]; }
        for (int i = 0; i < D; i++) u[i] = silu(u[i]);
    }
    mul(T, D, R + 2 * S, r->u, c->xp[layer][dir], r->p);
    float h[D * S]; memset(h, 0, sizeof h);
    for (int t = 0; t < T; t++) {
        const float *u = r->u + (size_t)t * D, *p = r->p + (size_t)t * (R + 2 * S), *B = p + R, *C = B + S, *z = r->uz + (size_t)t * 2 * D + D;
        float d[D], *o = r->u + (size_t)t * D;
        mul(1, R, D, p, c->dt[layer][dir], d);
        for (int i = 0; i < D; i++) d[i] = softplus(d[i] + db[i]);
        for (int i = 0; i < D; i++) {
            const float di = d[i], ui = u[i], du = di * ui, *a = A + i * S; float *hh = h + i * S, s = 0;
            for (int n = 0; n < S; n++) { hh[n] = fexp(di * a[n]) * hh[n] + du * B[n]; s += hh[n] * C[n]; }
            o[i] = (s + dd[i] * ui) * silu(z[i]);
        }
    }
    mul(T, D, H, r->u, c->ou[layer][dir], r->o);
}

/// Both directions in time for one frequency, x[T,H], changed in place.
static void along(const ks_cleaner *c, int layer, int T, float *x, const room *r) {
    const int *at = AT[layer];
    for (int t = 0; t < T; t++) norm(x + (size_t)t * H, w(c, at[NMW]), w(c, at[NMB]), r->nx + (size_t)t * H);
    mamba(c, layer, 0, T, r);
    memcpy(r->sum, r->o, sizeof(float) * (size_t)T * H);
    for (int a = 0, b = T - 1; a < b; a++, b--) for (int h = 0; h < H; h++) { float v = r->nx[(size_t)a * H + h]; r->nx[(size_t)a * H + h] = r->nx[(size_t)b * H + h]; r->nx[(size_t)b * H + h] = v; }
    mamba(c, layer, 1, T, r);
    for (int t = 0; t < T; t++) for (int h = 0; h < H; h++) x[(size_t)t * H + h] += .5f * (r->sum[(size_t)t * H + h] + r->o[(size_t)(T - 1 - t) * H + h]);
}

/// In place, n = 512. sign -1: there, +1: back (not divided by n).
static void fft(const ks_cleaner *c, float *re, float *im, int sign) {
    for (int i = 1, j = 0; i < N; i++) {
        int bit = N >> 1;
        for (; j & bit; bit >>= 1) j ^= bit;
        j ^= bit;
        if (i < j) { float v = re[i]; re[i] = re[j]; re[j] = v; v = im[i]; im[i] = im[j]; im[j] = v; }
    }
    for (int len = 2; len <= N; len <<= 1) for (int i = 0; i < N; i += len) for (int k = 0; k < len / 2; k++) {
        const float a = c->cs[k * (N / len)], b = sign * c->sn[k * (N / len)];
        const int p = i + k, q = p + len / 2;
        const float x = re[q] * a - im[q] * b, y = re[q] * b + im[q] * a;
        re[q] = re[p] - x; im[q] = im[p] - y; re[p] += x; im[p] += y;
    }
}

ks_cleaner *ks_clean_load(const char *path) {
    ks_cleaner *c = calloc(1, sizeof *c);
    FILE *f = c && path ? fopen(path, "rb") : NULL;
    if (f) {
        c->file = malloc(FILE_SIZE);
        if (!c->file || fread(c->file, 1, FILE_SIZE, f) != FILE_SIZE || fgetc(f) != EOF || memcmp(c->file, "PK\3\4", 4)) { free(c->file); c->file = NULL; }
        fclose(f);
    }
    if (!c || !c->file) { free(c); return NULL; }
    for (int l = 0; l < LAYERS; l++) for (int d = 0; d < 2; d++) {
        const int *at = AT[l] + MAMBA + d * PER;
        for (int i = 0; i < D * S; i++) c->a[l][d][i] = -expf(w(c, at[ALOG])[i]);
        for (int i = 0; i < 2 * D; i++) for (int j = 0; j < H; j++) c->in[l][d][j * 2 * D + i] = w(c, at[INW])[i * H + j];
        for (int i = 0; i < R + 2 * S; i++) for (int j = 0; j < D; j++) c->xp[l][d][j * (R + 2 * S) + i] = w(c, at[XPW])[i * D + j];
    }
    for (int l = 0; l < LAYERS; l++) for (int d = 0; d < 2; d++) {
        enum { G = H / GROUPS };
        const int *at = AT[l] + MAMBA + d * PER;
        for (int i = 0; i < D; i++) for (int j = 0; j < R; j++) c->dt[l][d][j * D + i] = w(c, at[DTW])[i * R + j];
        for (int i = 0; i < H; i++) for (int j = 0; j < D; j++) c->ou[l][d][j * H + i] = w(c, at[OUW])[i * D + j];
        const float *k = w(c, AT[l][d ? C2W : C1W]);   // [out, in, place]
        for (int h = 0; h < H; h++) for (int j = 0; j < G; j++) for (int p = 0; p < 5; p++) c->cv[l][d][((h / G * 5 + p) * G + j) * G + h % G] = k[(h * G + j) * 5 + p];
    }
    const float *fb = w(c, HEAD[0]);   // [80,257]
    int first = -1;
    for (int m = 0; m < MEL; m++) { float top = 0; for (int k = 0; k < FR; k++) top = fb[m * FR + k] > top ? fb[m * FR + k] : top; for (int k = 0; k < FR; k++) c->un[k][m] = fb[m * FR + k] / top; }
    for (int k = 0; k < FR; k++) {
        float s = 0; for (int m = 0; m < MEL; m++) s += c->un[k][m];
        if (s > 0 && first < 0) first = k;
        for (int m = 0; m < MEL; m++) c->un[k][m] /= s > 1e-3f ? s : 1e-3f;
    }
    if (first > 0) memcpy(c->un[0], c->un[first], sizeof c->un[0]);
    for (int i = 0; i < N; i++) c->window[i] = (float)(.5 - .5 * cos(2 * M_PI * i / N));
    for (int i = 0; i < N / 2; i++) { c->cs[i] = (float)cos(2 * M_PI * i / N); c->sn[i] = (float)sin(2 * M_PI * i / N); }
    return c;
}

void ks_clean_free(ks_cleaner *c) { if (c) { free(c->file); free(c); } }

int ks_clean(ks_cleaner *c, float *pcm, int n, float keep) {
    if (!c || !pcm || n < N || n > 16000 * 30) return -1;
    float top = 0;
    for (int i = 0; i < n; i++) { if (!isfinite(pcm[i])) return -1; top = fabsf(pcm[i]) > top ? fabsf(pcm[i]) : top; }
    if (top <= 1e-9f) return 0;
    const float scale = .707945784f / top;   // -3 dB, as in training
    const int T = 1 + n / HOP;
    const size_t TH = (size_t)T * H;
    int rc = -2;
    float *sp = malloc(sizeof(float) * (size_t)T * FR * 2);            // [T,257,2]
    float *mel = calloc(MEL * TH, sizeof(float));                       // [80,T,H]
    float *part = malloc(sizeof(float) * BLOCK * TH);
    float *fx = malloc(sizeof(float) * (FR + 4) * H * 3);
    float *out = calloc((size_t)n + 2 * N, sizeof(float)), *env = calloc((size_t)n + 2 * N, sizeof(float));
    room r = { malloc(sizeof(float) * TH), malloc(sizeof(float) * (size_t)T * 2 * D), malloc(sizeof(float) * (size_t)T * D),
               malloc(sizeof(float) * (size_t)T * (R + 2 * S)), malloc(sizeof(float) * TH), malloc(sizeof(float) * TH) };
    if (!sp || !mel || !part || !fx || !out || !env || !r.nx || !r.uz || !r.u || !r.p || !r.o || !r.sum) goto end;
    float *t1 = fx + (FR + 4) * H, *t2 = t1 + (FR + 4) * H;

    for (int t = 0; t < T; t++) {
        float re[N], im[N] = { 0 };
        for (int i = 0; i < N; i++) {
            int k = t * HOP - N / 2 + i;
            if (k < 0) k = -k;
            if (k >= n) k = 2 * (n - 1) - k;
            re[i] = pcm[k] * scale * c->window[i];
        }
        fft(c, re, im, -1);
        for (int k = 0; k < FR; k++) { sp[((size_t)t * FR + k) * 2] = re[k]; sp[((size_t)t * FR + k) * 2 + 1] = im[k]; }
    }

    // First layer, on all 257 frequencies; summed up into 80 mel bands.
    const float *ew = w(c, HEAD[1]), *eb = w(c, HEAD[2]), *fb = w(c, HEAD[0]);
    for (int from = 0; from < FR; from += BLOCK) {
        const int count = FR - from < BLOCK ? FR - from : BLOCK;
        for (int t = 0; t < T; t++) {
            for (int f = 0; f < FR; f++) {
                float *x = fx + f * H;
                memcpy(x, eb, sizeof(float) * H);
                for (int l = 0; l < 5; l++) if (t - 4 + l >= 0) {
                    const float *v = sp + ((size_t)(t - 4 + l) * FR + f) * 2;
                    for (int h = 0; h < H; h++) x[h] += ew[h * 10 + l] * v[0] + ew[h * 10 + 5 + l] * v[1];
                }
            }
            across(c, 0, FR, fx, t1, t2);
            for (int f = 0; f < count; f++) memcpy(part + f * TH + (size_t)t * H, fx + (from + f) * H, sizeof(float) * H);
        }
        for (int f = 0; f < count; f++) {
            along(c, 0, T, part + f * TH, &r);
            for (int m = 0; m < MEL; m++) { const float v = fb[m * FR + from + f]; if (v != 0) for (size_t i = 0; i < TH; i++) mel[m * TH + i] += v * part[f * TH + i]; }
        }
    }
    for (int l = 1; l < LAYERS; l++) {
        for (int t = 0; t < T; t++) {
            for (int m = 0; m < MEL; m++) memcpy(fx + m * H, mel + m * TH + (size_t)t * H, sizeof(float) * H);
            across(c, l, MEL, fx, t1, t2);
            for (int m = 0; m < MEL; m++) memcpy(mel + m * TH + (size_t)t * H, fx + m * H, sizeof(float) * H);
        }
        for (int m = 0; m < MEL; m++) along(c, l, T, mel + m * TH, &r);
    }

    const float *dw = w(c, HEAD[3]), db = w(c, HEAD[4])[0];
    for (int t = 0; t < T; t++) {
        float mask[MEL], re[N], im[N];
        for (int m = 0; m < MEL; m++) { float s = db; const float *x = mel + m * TH + (size_t)t * H; for (int h = 0; h < H; h++) s += dw[h] * x[h]; mask[m] = 1 / (1 + expf(-s)); }
        for (int k = 0; k < FR; k++) {
            float g = 0; for (int m = 0; m < MEL; m++) g += c->un[k][m] * mask[m];
            g = (g > 1 ? 1 : g) * (1 - keep) + keep;
            re[k] = sp[((size_t)t * FR + k) * 2] * g; im[k] = sp[((size_t)t * FR + k) * 2 + 1] * g;
            if (k && k < N / 2) { re[N - k] = re[k]; im[N - k] = -im[k]; }
        }
        im[0] = im[N / 2] = 0;
        fft(c, re, im, 1);
        for (int i = 0; i < N; i++) { out[t * HOP + i] += re[i] / N * c->window[i]; env[t * HOP + i] += c->window[i] * c->window[i]; }
    }
    rc = 0;
    for (int i = 0; i < n; i++) if (!isfinite(out[i + N / 2])) rc = -3;
    if (!rc) for (int i = 0; i < n; i++) pcm[i] = env[i + N / 2] > 1e-6f ? out[i + N / 2] / env[i + N / 2] / scale : pcm[i];
end:
    free(sp); free(mel); free(part); free(fx); free(out); free(env);
    free(r.nx); free(r.uz); free(r.u); free(r.p); free(r.o); free(r.sum);
    return rc;
}
