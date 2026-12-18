#ifndef FRAME_H
#define FRAME_H
#include <stdint.h>
uint8_t crc8_update(uint8_t crc, uint8_t data);
/* subsys_sev = whole SUBSYS:SEVERITY byte (high nibble subsystem, low nibble severity) */
void frame_assess(uint8_t out[8], uint8_t seq, uint8_t subsys_sev, uint8_t cls, uint8_t risk, uint8_t horizon);
void frame_heartbeat(uint8_t out[8], uint8_t seq);

/* STATUS frame muscle -> brain: SOF 0x5A, VER:TYPE 0x18, SEQ_ECHO, STATE, RAIL_MASK, FLAGS, ERR_COUNT, CRC8.
 * flags: bit0 guard tripped, bit1 brain silent, bit2 CRC error seen. */
typedef struct { uint8_t seq_echo, state, rail_mask, flags, err_count; } status_t;
void frame_status_build(uint8_t out[8], uint8_t seq_echo, uint8_t state, uint8_t rail_mask, uint8_t flags, uint8_t err_count);
/* returns 0 and fills out if SOF, type and CRC are right, else -1 */
int frame_status_parse(const uint8_t in[8], status_t *out);
#endif
