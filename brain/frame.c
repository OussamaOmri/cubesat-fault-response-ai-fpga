#include "frame.h"

uint8_t crc8_update(uint8_t crc, uint8_t data)
{
    crc ^= data;
    for (int i = 0; i < 8; i++) crc = (crc & 0x80) ? (uint8_t)((crc << 1) ^ 0x07) : (uint8_t)(crc << 1);
    return crc;
}

static void build(uint8_t out[8], uint8_t type, uint8_t seq, uint8_t ss, uint8_t cls, uint8_t risk, uint8_t hz)
{
    out[0] = 0xA5; out[1] = (uint8_t)(0x10 | type); out[2] = seq; out[3] = ss;
    out[4] = cls; out[5] = risk; out[6] = hz;
    uint8_t c = 0;
    for (int i = 1; i <= 6; i++) c = crc8_update(c, out[i]);
    out[7] = c;
}

void frame_assess(uint8_t out[8], uint8_t seq, uint8_t ss, uint8_t cls, uint8_t risk, uint8_t hz)
{ build(out, 0x1, seq, ss, cls, risk, hz); }

void frame_heartbeat(uint8_t out[8], uint8_t seq) { build(out, 0x2, seq, 0, 0, 0, 0); }

int frame_status_parse(const uint8_t in[8], status_t *out)
{
    if (in[0] != 0x5A || in[1] != 0x18) return -1;
    uint8_t c = 0;
    for (int i = 1; i <= 6; i++) c = crc8_update(c, in[i]);
    if (c != in[7]) return -1;
    out->seq_echo = in[2]; out->state = in[3]; out->rail_mask = in[4]; out->flags = in[5]; out->err_count = in[6];
    return 0;
}

void frame_status_build(uint8_t out[8], uint8_t seq_echo, uint8_t state, uint8_t rail_mask, uint8_t flags, uint8_t err_count)
{
    out[0] = 0x5A; out[1] = 0x18; out[2] = seq_echo; out[3] = state; out[4] = rail_mask; out[5] = flags; out[6] = err_count;
    uint8_t c = 0;
    for (int i = 1; i <= 6; i++) c = crc8_update(c, out[i]);
    out[7] = c;
}
