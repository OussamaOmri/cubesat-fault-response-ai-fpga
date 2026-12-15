#ifndef FEATURES_H
#define FEATURES_H
#include <stdint.h>

#define FEAT_MAX_LEN 1100          /* longest OPS-SAT-AD segment is 1040 samples */
#define N_FEATURES 14
/* order = the chosen subset b_no_shortcut, in dataset.csv order */
enum { F_MEAN, F_VAR, F_STD, F_KURTOSIS, F_SKEW, F_N_PEAKS, F_SMOOTH10_PEAKS, F_SMOOTH20_PEAKS,
       F_DIFF_PEAKS, F_DIFF2_PEAKS, F_DIFF_VAR, F_DIFF2_VAR, F_VAR_DIV_DURATION, F_VAR_DIV_LEN };

typedef struct {
    float buf[FEAT_MAX_LEN];
    int n;
    int overflow;                  /* samples dropped because the segment was too long */
} feat_state_t;

void feat_init(feat_state_t *s);
void feat_push(feat_state_t *s, float v);
/* Segments shorter than 3 samples give all zeros. NaN/inf results are mapped to 0 like ml/train_trees.clean(). */
void feat_finish(const feat_state_t *s, float duration_s, float out[N_FEATURES]);
#endif
