#ifndef FRAME_H
#define FRAME_H
#include <stdint.h>
uint8_t crc8_update(uint8_t crc, uint8_t data);
/* subsys_sev = whole SUBSYS:SEVERITY byte (high nibble subsystem, low nibble severity) */
void frame_assess(uint8_t out[8], uint8_t seq, uint8_t subsys_sev, uint8_t cls, uint8_t risk, uint8_t horizon);
void frame_heartbeat(uint8_t out[8], uint8_t seq);
#endif
