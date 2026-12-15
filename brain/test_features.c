/* Reads ml/out/segments.bin, runs the C feature extractor sample by sample, writes ml/out/features_c.bin.
 * segments.bin: int32 nseg; per segment: int32 len, float64 duration_s, len x float64 values.
 * features_c.bin: nseg x N_FEATURES float32. Comparison is done by ml/check_c_equiv.py. */
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include "features.h"

int main(int argc, char **argv)
{
    if (argc != 3) { fprintf(stderr, "usage: %s segments.bin features_c.bin\n", argv[0]); return 2; }
    FILE *in = fopen(argv[1], "rb"), *out = fopen(argv[2], "wb");
    if (!in || !out) { perror("open"); return 2; }
    int32_t nseg;
    if (fread(&nseg, 4, 1, in) != 1) return 2;
    static feat_state_t st;
    for (int i = 0; i < nseg; i++) {
        int32_t len; double dur;
        if (fread(&len, 4, 1, in) != 1 || fread(&dur, 8, 1, in) != 1) return 2;
        feat_init(&st);
        for (int j = 0; j < len; j++) {
            double v;
            if (fread(&v, 8, 1, in) != 1) return 2;
            feat_push(&st, (float)v);
        }
        if (st.overflow) { fprintf(stderr, "segment %d overflow\n", i); return 3; }
        float f[N_FEATURES];
        feat_finish(&st, (float)dur, f);
        fwrite(f, sizeof f, 1, out);
    }
    fclose(out);
    return 0;
}
