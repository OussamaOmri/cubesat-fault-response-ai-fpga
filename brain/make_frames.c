/* proba.bin (float32 model scores, one per slot) -> one 16-hex-digit ASSESS frame per line. */
#include <stdio.h>
#include <stdint.h>
#include "frame.h"
#include "assess_map.h"
#include "model_gbt.h"

int main(int argc, char **argv)
{
    if (argc != 3) { fprintf(stderr, "usage: %s proba.bin frames.hex\n", argv[0]); return 2; }
    FILE *in = fopen(argv[1], "rb"), *out = fopen(argv[2], "w");
    if (!in || !out) { perror("open"); return 2; }
    float p; unsigned slot = 0;
    while (fread(&p, sizeof p, 1, in) == 1) {
        uint8_t sev, risk, cls, hz, f[8];
        assess_from_proba(score_to_proba(p, GBT_OP_THR), &sev, &risk, &cls, &hz);
        frame_assess(f, (uint8_t)slot, sev, cls, risk, hz);
        for (int i = 0; i < 8; i++) fprintf(out, "%02X", f[i]);
        fputc('\n', out);
        slot++;
    }
    fclose(out);
    return 0;
}
