#ifndef ASSESS_MAP_H
#define ASSESS_MAP_H
#include <stdint.h>
/* Model probability -> ASSESS fields. Labels are binary, so class and horizon are 255 (unknown). */
void assess_from_proba(float p, uint8_t *sev, uint8_t *risk, uint8_t *cls, uint8_t *horizon);
/* Rescale a model score so the operating threshold thr maps to 0.5 (0 -> 0, 1 -> 1). */
float score_to_proba(float p, float thr);
#endif
