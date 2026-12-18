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

int main(int argc, char **argv)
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

    /* STATUS frame: expected bytes from ml/frame_ref.py status_frame(7, 3, 0b1011, 0b101, 2) */
    const uint8_t st[8] = {0x5A, 0x18, 0x07, 0x03, 0x0B, 0x05, 0x02, 0x61};
    status_t s;
    CHECK(frame_status_parse(st, &s) == 0);
    CHECK(s.seq_echo == 7 && s.state == 3 && s.rail_mask == 0x0B && s.flags == 5 && s.err_count == 2);
    uint8_t built[8];
    frame_status_build(built, 7, 3, 0x0B, 5, 2);
    CHECK(memcmp(built, st, 8) == 0);
    uint8_t bad[8]; memcpy(bad, st, 8);
    bad[7] ^= 1; CHECK(frame_status_parse(bad, &s) == -1);
    memcpy(bad, st, 8); bad[0] = 0xA5; CHECK(frame_status_parse(bad, &s) == -1);
    memcpy(bad, st, 8); bad[1] = 0x11; CHECK(frame_status_parse(bad, &s) == -1);

    /* optional: every STATUS frame the VHDL muscle sent during the replay must parse, and state and rails must agree */
    if (argc > 1) {
        FILE *fp = fopen(argv[1], "r");
        if (!fp) { perror("open"); return 2; }
        char line[64]; int n = 0;
        static const uint8_t rails_of[5] = {0x7, 0x7, 0x3, 0xB, 0x0};   /* NORMAL WATCH ISOLATE BACKUP SAFE */
        while (fgets(line, sizeof line, fp)) {
            uint8_t f[8]; unsigned v;
            for (int i = 0; i < 8; i++) { if (sscanf(line + 2 * i, "%2x", &v) != 1) return 2; f[i] = (uint8_t)v; }
            if (frame_status_parse(f, &s) != 0 || s.state > 4 || s.rail_mask != rails_of[s.state] || s.err_count != 0) {
                printf("FAIL status frame %d\n", n); fails++;
            }
            n++;
        }
        fclose(fp);
        CHECK(n > 0);
        printf("%d VHDL STATUS frames parsed\n", n);
    }

    printf(fails ? "FRAME FAIL\n" : "FRAME PASS\n");
    return fails != 0;
}
