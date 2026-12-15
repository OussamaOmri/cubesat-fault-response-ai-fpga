#include "assess_map.h"

void assess_from_proba(float p, uint8_t *sev, uint8_t *risk, uint8_t *cls, uint8_t *horizon)
{
    if (!(p >= 0.0f)) p = 0.0f;               /* also catches NaN */
    if (p > 1.0f) p = 1.0f;
    *risk = (uint8_t)(int)(p * 255.0f + 0.5f);
    if (p >= 0.5f) {
        int b = (int)((p - 0.5f) * 8.0f);
        *sev = (uint8_t)(8 + (b > 3 ? 3 : b));
    } else {
        *sev = 0;
    }
    *cls = 255; *horizon = 255;
}

float score_to_proba(float p, float thr)
{
    if (p < thr) return 0.5f * p / thr;
    return 0.5f + 0.5f * (p - thr) / (1.0f - thr);
}
