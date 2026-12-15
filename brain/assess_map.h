#ifndef ASSESS_MAP_H
#define ASSESS_MAP_H
#include <stdint.h>
/* Model probability -> ASSESS fields. Labels are binary, so class and horizon are 255 (unknown). */
void assess_from_proba(float p, uint8_t *sev, uint8_t *risk, uint8_t *cls, uint8_t *horizon);
#endif
