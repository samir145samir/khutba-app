#include "clean.h"
#include "clean_weights.h"
#include <math.h>
#include <stdatomic.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#ifdef __APPLE__
#include <Accelerate/Accelerate.h>
#include <dispatch/dispatch.h>
#else
#include <pthread.h>
#endif

// CleanMel S (Westlake University, github.com/Audio-WestlakeU/CleanMel) in plain C.
// It looks at the whole piece: along the frequencies in each frame, then along
// the time in both directions (Mamba). It gives a mask for 80 mel bands, which
// is put back onto the spectrum of the sound itself. Nothing is made up: a mask
// can only make parts of the sound quieter.
//
// The frames do not need each other across the frequencies, and the frequencies
// not along the time: both are shared out to WORKERS threads.

// Lets the compiler add up in any order (several numbers at once).
#ifdef __clang__
#pragma clang fp reassociate(on) contract(fast)
#endif

enum { N = 512, HOP = 128, FR = 257, MEL = 80, H = 96, D = 192, S = 16, R = 6, LAYERS = 8, GROUPS = 8, FILE_SIZE = 10101704 };
enum { BLOCK = 65 };   // frequencies of the first layer at a time: all at once would take 270 MB
enum { G = H / GROUPS, WORKERS = 3, FRAMES = 8 };   // frames that one worker takes at a time

typedef float v4 __attribute__((vector_size(16)));
typedef int32_t i4 __attribute__((vector_size(16)));
static inline v4 get(const float *p) { v4 v; memcpy(&v, p, sizeof v); return v; }
static inline void put(float *p, v4 v) { memcpy(p, &v, sizeof v); }

enum { N1W, N1B, C1W, C1B, P1, NFW, NFB, SQW, SQB, FUW, FUB, UNW, UNB, N2W, N2B, C2W, C2B, P2, NMW, NMB, MAMBA };
enum { INW, CVW, CVB, XPW, DTW, DTB, ALOG, DD, OUW, PER };

struct ks_cleaner {
    char *file;
    float a[LAYERS][2][D * S];      // -exp(A_log) / ln 2, for powers of two
    // Turned around, so that the result of each step lies in one row.
    float in[LAYERS][2][D * 2 * H], xp[LAYERS][2][D * (R + 2 * S)], dt[LAYERS][2][R * D], ou[LAYERS][2][D * H], cw[LAYERS][2][4 * D];
    float cv[LAYERS][2][GROUPS * 5 * G * G];   // [group, place, in, out]
    float em[10][H];                // encoder: [real, imaginary][place]
    float un[FR][MEL];              // mask of the mel bands -> mask of the frequencies
    float window[N], cs[N / 2], sn[N / 2];
};

static const float *w(const ks_cleaner *c, int at) { return (const float *)(const void *)(c->file + at); }

/// y[m,n] = x[m,k] * b[k,n]; the rows of x are `row` apart.
static void mul(int m, int k, int n, const float *restrict x, int row, const float *restrict b, float *restrict y) {
#ifdef __APPLE__
    cblas_sgemm(CblasRowMajor, CblasNoTrans, CblasNoTrans, m, n, k, 1, x, row, b, n, 0, y, n);
#else
    for (int i = 0; i < m; i++) {
        float *restrict o = y + (size_t)i * n;
        memset(o, 0, sizeof(float) * (size_t)n);
        const float *v = x + (size_t)i * row;
        int j = 0;
        for (; j + 4 <= k; j += 4) {
            const float *p = b + (size_t)j * n, *q = p + n, *r = q + n, *t = r + n;
            for (int l = 0; l < n; l++) o[l] += v[j] * p[l] + v[j + 1] * q[l] + v[j + 2] * r[l] + v[j + 3] * t[l];
        }
        for (; j < k; j++) for (int l = 0; l < n; l++) o[l] += v[j] * b[(size_t)j * n + l];
    }
#endif
}

/// y[m,n] = x[m,k] * b[n,k] turned around
static void mult(int m, int k, int n, const float *restrict x, const float *restrict b, float *restrict y) {
#ifdef __APPLE__
    cblas_sgemm(CblasRowMajor, CblasNoTrans, CblasTrans, m, n, k, 1, x, k, b, k, 0, y, n);
#else
    for (int i = 0; i < m; i++) for (int j = 0; j < n; j++) {
        const float *p = x + (size_t)i * k, *q = b + (size_t)j * k;
        v4 a = { 0 }; int l = 0;
        for (; l + 4 <= k; l += 4) a += get(p + l) * get(q + l);
        float s = a[0] + a[1] + a[2] + a[3];
        for (; l < k; l++) s += p[l] * q[l];
        y[(size_t)i * n + j] = s;
    }
#endif
}

/// Calls job(ctx, worker, i) for every i below n, each worker on its own thread.
typedef struct { void (*job)(void *, int, int); void *ctx; int n; atomic_int next, worker; } share;
static void work(void *arg, size_t unused) {
    (void)unused;
    share *s = arg;
    const int me = atomic_fetch_add(&s->worker, 1);
    for (int i; (i = atomic_fetch_add(&s->next, 1)) < s->n; ) s->job(s->ctx, me, i);
}
#ifndef __APPLE__
static void *worker(void *arg) { work(arg, 0); return NULL; }
#endif
static void spread(int n, void (*job)(void *, int, int), void *ctx) {
    share s = { .job = job, .ctx = ctx, .n = n };
#ifdef __APPLE__
    dispatch_apply_f(WORKERS, DISPATCH_APPLY_AUTO, &s, work);
#else
    pthread_t t[WORKERS]; int there[WORKERS];
    for (int i = 1; i < WORKERS; i++) there[i] = !pthread_create(&t[i], NULL, worker, &s);
    work(&s, 0);
    for (int i = 1; i < WORKERS; i++) if (there[i]) pthread_join(t[i], NULL);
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
/// 2^x for x <= 0, good to about 1e-7.
static inline v4 pow2(v4 x) {
    const i4 low = x < -126.f;
    x = (v4)(((i4)x & ~low) | ((i4)((v4){ 0 } - 126.f) & low));
    const i4 q = __builtin_convertvector(x - .5f, i4);   // cut towards zero: rounds to the nearest
    const v4 r = x - __builtin_convertvector(q, v4);
    const v4 e = 1.00000008f + r * (.693147188f + r * (.240221075f + r * (.0555035711f + r * (.00967603192f + r * .00133908634f))));
    return (v4)((i4)e + (q << 23));
}

static void norm(const float *x, const float *g, const float *b, float *y) {
    float mean = 0, var = 0;
    for (int i = 0; i < H; i++) mean += x[i];
    mean /= H;
    for (int i = 0; i < H; i++) var += (x[i] - mean) * (x[i] - mean);
    const float k = 1 / sqrtf(var / H + 1e-5f);
    for (int i = 0; i < H; i++) y[i] = (x[i] - mean) * k * g[i] + b[i];
}

/// `rows` frequencies of one group of the convolution at once.
static inline __attribute__((always_inline)) void group(int rows, const float *q, const float *k, const float *kb, float *y) {
    v4 o[4][3];
    for (int r = 0; r < rows; r++) for (int i = 0; i < 3; i++) o[r][i] = get(kb + 4 * i);
    for (int l = 0; l < 5; l++) for (int j = 0; j < G; j++, k += G) {
        const v4 a = get(k), b = get(k + 4), c = get(k + 8);
        for (int r = 0; r < rows; r++) { const float v = q[(r + l) * H + j]; o[r][0] += v * a; o[r][1] += v * b; o[r][2] += v * c; }
    }
    for (int r = 0; r < rows; r++) for (int i = 0; i < 3; i++) put(y + r * H + 4 * i, o[r][i]);
}

/// Convolution along the frequencies of one frame, x[F,H], added to x from..<to.
/// Reads two more on each side. t: room for (F + 4) * H, y: F * H.
static void fconv(const ks_cleaner *c, const int *at, const float *kw, int F, int from, int to, float *restrict x, float *restrict t, float *restrict y) {
    _Static_assert(G == 12, "group() is written for three times four");
    const float *kb = w(c, at[3]), *p = w(c, at[4]);
    for (int f = from - 2; f < to + 2; f++) {
        if (f < 0 || f >= F) memset(t + (f + 2) * H, 0, sizeof(float) * H);
        else norm(x + f * H, w(c, at[0]), w(c, at[1]), t + (f + 2) * H);
    }
    for (int g = 0; g < GROUPS; g++) {
        int f = from;
        for (; f + 4 <= to; f += 4) group(4, t + f * H + g * G, kw + g * 5 * G * G, kb + g * G, y + f * H + g * G);
        for (; f < to; f++) group(1, t + f * H + g * G, kw + g * 5 * G * G, kb + g * G, y + f * H + g * G);
    }
    for (int f = from; f < to; f++) for (int h = 0; h < H; h++) { const float v = y[f * H + h]; x[f * H + h] += v > 0 ? v : p[h] * v; }
}

/// What one worker needs: along the time nx, uz, u, d, p, o, sum; across the frequencies x, t, y, n, s, z.
typedef struct { float *nx, *uz, *u, *d, *p, *o, *sum, *x, *t, *y, *n, *s, *z; } room;

static int make(room *r, int T) {
    const size_t t = (size_t)T * sizeof(float), x = FRAMES * FR * sizeof(float);
    return (r->nx = malloc(t * H)) && (r->uz = malloc(t * 2 * D)) && (r->u = malloc(t * D)) && (r->d = malloc(t * D)) && (r->p = malloc(t * (R + 2 * S)))
        && (r->o = malloc(t * H)) && (r->sum = malloc(t * H)) && (r->x = malloc(x * H)) && (r->n = malloc(x * H)) && (r->s = malloc(x * H)) && (r->z = malloc(x * H))
        && (r->t = malloc(sizeof(float) * (FR + 4) * H)) && (r->y = malloc(sizeof(float) * FR * H));
}
static void drop(room *r) {
    free(r->nx); free(r->uz); free(r->u); free(r->d); free(r->p); free(r->o); free(r->sum);
    free(r->x); free(r->t); free(r->y); free(r->n); free(r->s); free(r->z);
}

/// Squeeze the channels of x[frames,F,H] to Q, then one matrix over all
/// frequencies for each of them: z[frames,F,Q].
static void squeeze(const ks_cleaner *c, int layer, int frames, int F, const room *r, float *z) {
    const int *at = AT[layer], Q = layer ? H : 8, B = frames * F;
    const float *sb = w(c, at[SQB]), *fw = w(c, at[FUW]), *fb = w(c, at[FUB]);
    for (int f = 0; f < B; f++) norm(r->x + f * H, w(c, at[NFW]), w(c, at[NFB]), r->n + f * H);
    mult(B, H, Q, r->n, w(c, at[SQW]), r->s);
    for (int q = 0; q < Q; q++) for (int f = 0; f < B; f++) r->n[q * B + f] = r->s[f * Q + q] + sb[q];
    for (int i = 0; i < Q * B; i++) r->n[i] = silu(r->n[i]);
    for (int q = 0; q < Q; q++) mult(frames, F, F, r->n + q * B, fw + (size_t)q * F * F, r->s + q * B);
    for (int t = 0; t < frames; t++) for (int f = 0; f < F; f++) for (int q = 0; q < Q; q++) z[(t * F + f) * Q + q] = r->s[q * B + t * F + f] + fb[q * F + f];
}

/// Back to all channels and added to x[count,H].
static void unsqueeze(const ks_cleaner *c, int layer, int count, const float *z, float *x, const room *r) {
    const int *at = AT[layer], Q = layer ? H : 8;
    const float *ub = w(c, at[UNB]);
    mult(count, Q, H, z, w(c, at[UNW]), r->s);
    for (int f = 0; f < count; f++) for (int h = 0; h < H; h++) x[f * H + h] += silu(r->s[f * H + h] + ub[h]);
}

/// One direction in time for one frequency, x[T,H], to r->o.
static void mamba(const ks_cleaner *c, int layer, int dir, int T, const room *r) {
    const int *at = AT[layer] + MAMBA + dir * PER;
    const float *cw = c->cw[layer][dir], *cb = w(c, at[CVB]), *db = w(c, at[DTB]), *dd = w(c, at[DD]), *A = c->a[layer][dir];
    mul(T, H, 2 * D, r->nx, H, c->in[layer][dir], r->uz);
    for (int t = 0; t < T; t++) {
        float *restrict u = r->u + (size_t)t * D;
        for (int i = 0; i < D; i++) u[i] = cb[i];
        for (int l = t < 3 ? 3 - t : 0; l < 4; l++) { const float *v = r->uz + (size_t)(t - 3 + l) * 2 * D, *k = cw + l * D; for (int i = 0; i < D; i++) u[i] += k[i] * v[i]; }
        for (int i = 0; i < D; i++) u[i] = silu(u[i]);
    }
    mul(T, D, R + 2 * S, r->u, D, c->xp[layer][dir], r->p);
    mul(T, R, D, r->p, R + 2 * S, c->dt[layer][dir], r->d);
    v4 h[D * S / 4]; memset(h, 0, sizeof h);
    for (int t = 0; t < T; t++) {
        const float *p = r->p + (size_t)t * (R + 2 * S) + R, *z = r->uz + (size_t)t * 2 * D + D;
        float *restrict d = r->d + (size_t)t * D, *restrict o = r->u + (size_t)t * D;
        v4 B[S / 4], C[S / 4];
        for (int n = 0; n < S / 4; n++) { B[n] = get(p + 4 * n); C[n] = get(p + S + 4 * n); }
        for (int i = 0; i < D; i++) d[i] = softplus(d[i] + db[i]);
        for (int i = 0; i < D; i++) {
            const float di = d[i], du = di * o[i];
            v4 *hh = h + i * (S / 4), s = { 0 };
            for (int n = 0; n < S / 4; n++) { hh[n] = pow2(di * get(A + i * S + 4 * n)) * hh[n] + du * B[n]; s += hh[n] * C[n]; }
            d[i] = (s[0] + s[1]) + (s[2] + s[3]);
        }
        for (int i = 0; i < D; i++) o[i] = (d[i] + dd[i] * o[i]) * silu(z[i]);
    }
    mul(T, D, H, r->u, D, c->ou[layer][dir], r->o);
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
        for (int i = 0; i < D * S; i++) c->a[l][d][i] = (float)(-exp(w(c, at[ALOG])[i]) * 1.4426950408889634);
        for (int i = 0; i < 2 * D; i++) for (int j = 0; j < H; j++) c->in[l][d][j * 2 * D + i] = w(c, at[INW])[i * H + j];
        for (int i = 0; i < R + 2 * S; i++) for (int j = 0; j < D; j++) c->xp[l][d][j * (R + 2 * S) + i] = w(c, at[XPW])[i * D + j];
    }
    for (int l = 0; l < LAYERS; l++) for (int d = 0; d < 2; d++) {
        const int *at = AT[l] + MAMBA + d * PER;
        for (int i = 0; i < D; i++) for (int j = 0; j < R; j++) c->dt[l][d][j * D + i] = w(c, at[DTW])[i * R + j];
        for (int i = 0; i < H; i++) for (int j = 0; j < D; j++) c->ou[l][d][j * H + i] = w(c, at[OUW])[i * D + j];
        for (int i = 0; i < D; i++) for (int j = 0; j < 4; j++) c->cw[l][d][j * D + i] = w(c, at[CVW])[i * 4 + j];
        const float *k = w(c, AT[l][d ? C2W : C1W]);   // [out, in, place]
        for (int h = 0; h < H; h++) for (int j = 0; j < G; j++) for (int p = 0; p < 5; p++) c->cv[l][d][((h / G * 5 + p) * G + j) * G + h % G] = k[(h * G + j) * 5 + p];
    }
    for (int h = 0; h < H; h++) for (int l = 0; l < 10; l++) c->em[l][h] = w(c, HEAD[1])[h * 10 + l];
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

typedef struct {
    const ks_cleaner *c;
    int T, layer, from, count;
    float *sp, *mel, *part, *low;   // [T,257,2], [80,T,H], [BLOCK,T,H], [T,257,8]
    room r[WORKERS];
} task;

static int frames(const task *k, int i) { const int left = k->T - i * FRAMES; return left < FRAMES ? left : FRAMES; }

/// The sound as the first layer takes it: frequencies from..<to of frame t.
static void encode(const task *k, int t, int from, int to, float *x) {
    const float *eb = w(k->c, HEAD[2]);
    for (int f = from; f < to; f++) {
        float *restrict o = x + f * H;
        memcpy(o, eb, sizeof(float) * H);
        for (int l = t < 4 ? 4 - t : 0; l < 5; l++) {
            const float *v = k->sp + ((size_t)(t - 4 + l) * FR + f) * 2, *a = k->c->em[l], *b = k->c->em[5 + l];
            for (int h = 0; h < H; h++) o[h] += a[h] * v[0] + b[h] * v[1];
        }
    }
}

/// First layer, once for all blocks: what each frame knows about all its frequencies.
static void lowJob(void *p, int me, int i) {
    const task *k = p; const room *r = &k->r[me];
    const int n = frames(k, i), t0 = i * FRAMES;
    for (int t = 0; t < n; t++) {
        float *x = r->x + t * FR * H;
        encode(k, t0 + t, 0, FR, x);
        fconv(k->c, AT[0] + N1W, k->c->cv[0][0], FR, 0, FR, x, r->t, r->y);
    }
    squeeze(k->c, 0, n, FR, r, k->low + (size_t)t0 * FR * 8);
}

/// First layer across the frequencies of one block; each convolution needs two more on each side.
static void blockJob(void *p, int me, int i) {
    const task *k = p; const room *r = &k->r[me];
    const int from = k->from, to = from + k->count, a = from > 2 ? from - 2 : 0, b = to + 2 < FR ? to + 2 : FR;
    for (int t = i * FRAMES, end = t + frames(k, i); t < end; t++) {
        encode(k, t, a > 2 ? a - 2 : 0, b + 2 < FR ? b + 2 : FR, r->x);
        fconv(k->c, AT[0] + N1W, k->c->cv[0][0], FR, a, b, r->x, r->t, r->y);
        unsqueeze(k->c, 0, b - a, k->low + ((size_t)t * FR + a) * 8, r->x + a * H, r);
        fconv(k->c, AT[0] + N2W, k->c->cv[0][1], FR, from, to, r->x, r->t, r->y);
        for (int f = from; f < to; f++) memcpy(k->part + ((size_t)(f - from) * k->T + t) * H, r->x + f * H, sizeof(float) * H);
    }
}

static void blockAlong(void *p, int me, int f) { const task *k = p; along(k->c, 0, k->T, k->part + (size_t)f * k->T * H, &k->r[me]); }

/// The frequencies of the block added up into mel band m.
static void melJob(void *p, int me, int m) {
    (void)me;
    const task *k = p; const size_t TH = (size_t)k->T * H;
    const float *fb = w(k->c, HEAD[0]) + m * FR + k->from; float *restrict o = k->mel + m * TH;
    for (int f = 0; f < k->count; f++) if (fb[f] != 0) { const float v = fb[f], *x = k->part + f * TH; for (size_t i = 0; i < TH; i++) o[i] += v * x[i]; }
}

/// All other layers, across the mel bands.
static void acrossJob(void *p, int me, int i) {
    const task *k = p; const room *r = &k->r[me];
    const int n = frames(k, i), l = k->layer; const size_t t0 = (size_t)i * FRAMES;
    for (int m = 0; m < MEL; m++) for (int t = 0; t < n; t++) memcpy(r->x + (t * MEL + m) * H, k->mel + ((size_t)m * k->T + t0 + (size_t)t) * H, sizeof(float) * H);
    for (int t = 0; t < n; t++) fconv(k->c, AT[l] + N1W, k->c->cv[l][0], MEL, 0, MEL, r->x + t * MEL * H, r->t, r->y);
    squeeze(k->c, l, n, MEL, r, r->z);
    unsqueeze(k->c, l, n * MEL, r->z, r->x, r);
    for (int t = 0; t < n; t++) fconv(k->c, AT[l] + N2W, k->c->cv[l][1], MEL, 0, MEL, r->x + t * MEL * H, r->t, r->y);
    for (int m = 0; m < MEL; m++) for (int t = 0; t < n; t++) memcpy(k->mel + ((size_t)m * k->T + t0 + (size_t)t) * H, r->x + (t * MEL + m) * H, sizeof(float) * H);
}

static void alongJob(void *p, int me, int m) { const task *k = p; along(k->c, k->layer, k->T, k->mel + (size_t)m * k->T * H, &k->r[me]); }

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
    float *low = malloc(sizeof(float) * (size_t)T * FR * 8);
    float *out = calloc((size_t)n + 2 * N, sizeof(float)), *env = calloc((size_t)n + 2 * N, sizeof(float));
    task k = { .c = c, .T = T, .sp = sp, .mel = mel, .part = part, .low = low };
    if (!sp || !mel || !part || !low || !out || !env) goto end;
    for (int i = 0; i < WORKERS; i++) if (!make(&k.r[i], T)) goto end;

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
    const int parts = (T + FRAMES - 1) / FRAMES;
    spread(parts, lowJob, &k);
    for (k.from = 0; k.from < FR; k.from += BLOCK) {
        k.count = FR - k.from < BLOCK ? FR - k.from : BLOCK;
        spread(parts, blockJob, &k);
        spread(k.count, blockAlong, &k);
        spread(MEL, melJob, &k);
    }
    for (k.layer = 1; k.layer < LAYERS; k.layer++) {
        spread(parts, acrossJob, &k);
        spread(MEL, alongJob, &k);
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
    for (int i = 0; i < WORKERS; i++) drop(&k.r[i]);
    free(sp); free(mel); free(part); free(low); free(out); free(env);
    return rc;
}
