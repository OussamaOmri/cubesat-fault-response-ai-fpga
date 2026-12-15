#include <stdio.h>
#include <string.h>
#include <stdint.h>
#include "frame.h"
#include "assess_map.h"

static int fails;
#define CHECK(c) do { if (!(c)) { printf("FAIL line %d: %s\n", __LINE__, #c); fails++; } } while (0)

static void map(float p, int sev, int risk)
{
    uint8_t s, r, c, h;
    assess_from_proba(p, &s, &r, &c, &h);
    if (s != sev || r != risk || c != 255 || h != 255) {
        printf("FAIL p=%g got sev %u risk %u, want %d %d\n", (double)p, s, r, sev, risk); fails++;
    }
}

int main(void)
{
    uint8_t c = 0;
    for (const char *p = "123456789"; *p; p++) c = crc8_update(c, (uint8_t)*p);
    CHECK(c == 0xF4);

    /* expected bytes come from ml/frame_ref.py (assess_frame(1,0x23,2,0xC8,3), heartbeat_frame(7)) */
    uint8_t f[8];
    const uint8_t want[8] = {0xA5, 0x11, 0x01, 0x23, 0x02, 0xC8, 0x03, 0xBB};
    frame_assess(f, 1, 0x23, 0x02, 0xC8, 0x03);
    CHECK(memcmp(f, want, 8) == 0);
    const uint8_t hb[8] = {0xA5, 0x12, 0x07, 0, 0, 0, 0, 0xE5};
    frame_heartbeat(f, 7);
    CHECK(memcmp(f, hb, 8) == 0);

    map(0.49f, 0, 125);
    map(0.50f, 8, 128);
    map(0.625f, 9, 159);
    map(0.8f, 10, 204);
    map(1.0f, 11, 255);
    map(0.0f, 0, 0);
    map(-1.0f, 0, 0);
    map(2.0f, 11, 255);
    map(0.0f / 0.0f, 0, 0);

    CHECK(score_to_proba(0.0f, 0.166f) == 0.0f);
    CHECK(score_to_proba(0.166f, 0.166f) == 0.5f);
    CHECK(score_to_proba(1.0f, 0.166f) == 1.0f);
    CHECK(score_to_proba(0.083f, 0.166f) > 0.24f && score_to_proba(0.083f, 0.166f) < 0.26f);

    printf(fails ? "FRAME FAIL\n" : "FRAME PASS\n");
    return fails != 0;
}
