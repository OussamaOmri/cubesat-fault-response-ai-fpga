#include "features.h"
#include <math.h>
#include <string.h>

void feat_init(feat_state_t *s) { s->n = 0; s->overflow = 0; }

void feat_push(feat_state_t *s, float v)
{
    if (s->n < FEAT_MAX_LEN) s->buf[s->n++] = v; else s->overflow = 1;
}

/* scipy.signal.find_peaks(x, prominence=0.1*(max-min)) peak count: same plateau and prominence rules. */
static int count_peaks(const float *x, int n)
{
    if (n < 3) return 0;
    float lo = x[0], hi = x[0];
    for (int i = 1; i < n; i++) { if (x[i] < lo) lo = x[i]; if (x[i] > hi) hi = x[i]; }
    const float pmin = 0.1f * (hi - lo);
    int count = 0;
    int i = 1, imax = n - 1;
    while (i < imax) {
        if (x[i - 1] < x[i]) {
            int ahead = i + 1;
            while (ahead < imax && x[ahead] == x[i]) ahead++;
            if (x[ahead] < x[i]) {
                int peak = (i + ahead - 1) / 2;
                float lmin = x[peak], rmin = x[peak];
                for (int j = peak; j >= 0 && x[j] <= x[peak]; j--) if (x[j] < lmin) lmin = x[j];
                for (int j = peak; j < n && x[j] <= x[peak]; j++) if (x[j] < rmin) rmin = x[j];
                if (x[peak] - (lmin > rmin ? lmin : rmin) >= pmin) count++;
                i = ahead;
            }
        }
        i++;
    }
    return count;
}

static float variance(const float *x, int n)
{
    if (n < 1) return 0.0f;
    float m = 0.0f;
    for (int i = 0; i < n; i++) m += x[i];
    m /= (float)n;
    float v = 0.0f;
    for (int i = 0; i < n; i++) { float d = x[i] - m; v += d * d; }
    return v / (float)n;
}

/* np.convolve(x, ones(k)/k, mode="same"): output length max(n,k), start offset (min(n,k)-1)/2 */
static int smooth(const float *x, int n, int k, float *y)
{
    int S = n > k ? n : k, start = ((n < k ? n : k) - 1) / 2;
    for (int i = 0; i < S; i++) {
        int m = i + start;
        int lo = m - (k - 1); if (lo < 0) lo = 0;
        int hi = m;           if (hi > n - 1) hi = n - 1;
        float acc = 0.0f;
        for (int j = lo; j <= hi; j++) acc += x[j];
        y[i] = acc / (float)k;
    }
    return S;
}

static float fin(float v) { return isfinite(v) ? v : 0.0f; }

void feat_finish(const feat_state_t *s, float duration_s, float out[N_FEATURES])
{
    memset(out, 0, sizeof(float) * N_FEATURES);
    const int n = s->n;
    if (n < 3) return;
    const float *x = s->buf;

    float mean = 0.0f;
    for (int i = 0; i < n; i++) mean += x[i];
    mean /= (float)n;
    float m2 = 0.0f, m3 = 0.0f, m4 = 0.0f;
    for (int i = 0; i < n; i++) { float d = x[i] - mean, d2 = d * d; m2 += d2; m3 += d2 * d; m4 += d2 * d2; }
    m2 /= (float)n; m3 /= (float)n; m4 /= (float)n;

    out[F_MEAN] = mean;
    out[F_VAR] = m2;
    out[F_STD] = sqrtf(m2);
    out[F_SKEW] = fin(m3 / (m2 * sqrtf(m2)));
    out[F_KURTOSIS] = fin(m4 / (m2 * m2) - 3.0f);
    out[F_N_PEAKS] = (float)count_peaks(x, n);

    static float t1[FEAT_MAX_LEN + 20], t2[FEAT_MAX_LEN + 20];   /* scratch, not reentrant */
    out[F_SMOOTH10_PEAKS] = (float)count_peaks(t1, smooth(x, n, 10, t1));
    out[F_SMOOTH20_PEAKS] = (float)count_peaks(t1, smooth(x, n, 20, t1));
    for (int i = 0; i < n - 1; i++) t1[i] = x[i + 1] - x[i];
    out[F_DIFF_PEAKS] = (float)count_peaks(t1, n - 1);
    out[F_DIFF_VAR] = variance(t1, n - 1);
    for (int i = 0; i < n - 2; i++) t2[i] = t1[i + 1] - t1[i];
    out[F_DIFF2_PEAKS] = (float)count_peaks(t2, n - 2);
    out[F_DIFF2_VAR] = variance(t2, n - 2);
    out[F_VAR_DIV_DURATION] = duration_s > 0.0f ? fin(m2 / duration_s) : 0.0f;
    out[F_VAR_DIV_LEN] = m2 / (float)n;
}
