#ifndef KS_CLEAN_H
#define KS_CLEAN_H
#ifdef __cplusplus
extern "C" {
#endif

/// Takes echo and murmur out of a piece of speech before it is written
/// (CleanMel S, offline, mask). One call at a time.
typedef struct ks_cleaner ks_cleaner;

/// `path`: offline_CleanMel_S_mask.ckpt. NULL: it does not work.
ks_cleaner *ks_clean_load(const char *path);
void ks_clean_free(ks_cleaner *c);

/// 16 kHz mono, at most 30 s, changed in place. `keep`: how much of the
/// unchanged sound stays in it (0 to 1). 0: worked. Otherwise `pcm` is as it was.
int ks_clean(ks_cleaner *c, float *pcm, int n, float keep);

#ifdef __cplusplus
}
#endif
#endif
