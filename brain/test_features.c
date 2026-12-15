/* Reads ml/out/segments.bin, runs the C feature extractor sample by sample, writes ml/out/features_c.bin.
 * segments.bin: int32 nseg; per segment: int32 len, float64 duration_s, len x float64 values.
 * features_c.bin / proba_c.bin: C features and model probability per segment (float32).
 * features_py.bin -> proba_from_py.bin: the C model alone, on features computed in Python.
 * Comparison is done by ml/check_c_equiv.py. */
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include "features.h"
#include "model_gbt.h"

int main(int argc, char **argv)
{
    if (argc != 6) { fprintf(stderr, "usage: %s segments.bin features_c.bin proba_c.bin features_py.bin proba_from_py.bin\n", argv[0]); return 2; }
    FILE *in = fopen(argv[1], "rb"), *out = fopen(argv[2], "wb"), *pout = fopen(argv[3], "wb");
    if (!in || !out || !pout) { perror("open"); return 2; }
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
        float p = gbt_predict_proba(f);
        fwrite(&p, sizeof p, 1, pout);
    }
    fclose(out); fclose(pout);
    FILE *fi = fopen(argv[4], "rb"), *fo = fopen(argv[5], "wb");
    if (!fi || !fo) { perror("open"); return 2; }
    float x[N_FEATURES];
    while (fread(x, sizeof x, 1, fi) == 1) { float p = gbt_predict_proba(x); fwrite(&p, sizeof p, 1, fo); }
    fclose(fi); fclose(fo);
    return 0;
}
