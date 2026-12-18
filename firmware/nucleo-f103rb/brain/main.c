/* The brain on the chip: receives one telemetry segment from the PC, runs the same C code as the PC build
   (features.c, model_gbt.c, assess_map.c, frame.c) and answers with the ASSESS frame it would send to the FPGA,
   plus the model score, the 14 features and the cycle counts, so the PC can check everything.

   PC -> board : 0xB5, seq, len (u16), duration (f32), len x f32 samples, crc8 over everything after 0xB5. Little endian.
   board -> PC : ASSESS frame (8 bytes), score (f32), cycles feat_finish (u32), cycles model (u32), flags (u8), 14 x f32 features.
   flags: bit0 = request CRC ok, bit1 = a byte was lost on the serial port (overrun), bit2 = length out of range. */
#include <stdint.h>
#include <string.h>
#include "features.h"
#include "model_gbt.h"
#include "frame.h"
#include "assess_map.h"

#define REG(a) (*(volatile uint32_t *)(a))
#define RCC_CR       REG(0x40021000)
#define RCC_CFGR     REG(0x40021004)
#define RCC_APB1ENR  REG(0x4002101C)
#define RCC_APB2ENR  REG(0x40021018)
#define FLASH_ACR    REG(0x40022000)
#define GPIOA_CRL    REG(0x40010800)
#define GPIOA_ODR    REG(0x4001080C)
#define USART2_SR    REG(0x40004400)
#define USART2_DR    REG(0x40004404)
#define USART2_BRR   REG(0x40004408)
#define USART2_CR1   REG(0x4000440C)
#define DEMCR        REG(0xE000EDFC)
#define DWT_CTRL     REG(0xE0001000)
#define DWT_CYCCNT   REG(0xE0001004)

#ifndef BAUD
#define BAUD 921600u
#endif

static uint32_t clock_init(void)
{
    uint32_t t = 200000;
    RCC_CR |= (1u << 16) | (1u << 18);                   /* HSEON, HSEBYP: 8 MHz from the ST-Link */
    while (!(RCC_CR & (1u << 17)) && --t) {}
    uint32_t hz;
    FLASH_ACR = 0x12;
    if (t) { RCC_CFGR = (1u << 16) | (7u << 18) | (4u << 8); hz = 72000000u; }
    else   { RCC_CFGR = (14u << 18) | (4u << 8);          hz = 64000000u; }
    RCC_CR |= 1u << 24;
    while (!(RCC_CR & (1u << 25))) {}
    RCC_CFGR |= 2u;
    while (((RCC_CFGR >> 2) & 3u) != 2u) {}
    return hz;
}

static uint32_t overruns;

static uint8_t get(void)
{
    uint32_t sr;
    while (!((sr = USART2_SR) & (1u << 5))) {}
    if (sr & (1u << 3)) overruns++;                      /* ORE: a byte was lost */
    return (uint8_t)USART2_DR;
}

static void put(uint8_t c) { while (!(USART2_SR & (1u << 7))) {} USART2_DR = c; }
static void put_n(const void *p, unsigned n) { const uint8_t *b = p; while (n--) put(*b++); }

static feat_state_t st;

int main(void)
{
    uint32_t cpu = clock_init();
    RCC_APB2ENR |= 1u << 2;
    RCC_APB1ENR |= 1u << 17;
    GPIOA_CRL = (GPIOA_CRL & ~(0xFu << 8) & ~(0xFu << 20)) | (0xAu << 8) | (0x2u << 20);
    USART2_BRR = ((cpu / 2) + BAUD / 2) / BAUD;
    USART2_CR1 = (1u << 13) | (1u << 3) | (1u << 2);
    DEMCR |= 1u << 24;                                   /* trace enable, needed for the cycle counter */
    DWT_CYCCNT = 0; DWT_CTRL |= 1u;

    for (;;) {
        if (get() != 0xB5) continue;
        uint8_t crc = 0, b[4], seq = get(), flags = 0;
        uint32_t ov0 = overruns;
        crc = crc8_update(crc, seq);
        for (int i = 0; i < 2; i++) { b[i] = get(); crc = crc8_update(crc, b[i]); }
        uint16_t len = (uint16_t)(b[0] | (b[1] << 8));
        for (int i = 0; i < 4; i++) { b[i] = get(); crc = crc8_update(crc, b[i]); }
        float duration; memcpy(&duration, b, 4);
        feat_init(&st);
        int range_ok = len >= 1 && len <= FEAT_MAX_LEN;
        for (uint16_t k = 0; k < len; k++) {             /* always consume len samples to stay in step */
            for (int i = 0; i < 4; i++) { b[i] = get(); crc = crc8_update(crc, b[i]); }
            if (range_ok) { float v; memcpy(&v, b, 4); feat_push(&st, v); }
        }
        uint8_t rx_crc = get();
        if (rx_crc == crc) flags |= 1;
        if (overruns != ov0) flags |= 2;
        if (!range_ok) flags |= 4;

        float f[N_FEATURES], p = 0.0f;
        uint32_t c_feat = 0, c_model = 0;
        uint8_t sev = 0, risk = 0, cls = 255, hz = 255, frame[8];
        if (flags == 1) {
            uint32_t t0 = DWT_CYCCNT;
            feat_finish(&st, duration, f);
            uint32_t t1 = DWT_CYCCNT;
            p = gbt_predict_proba(f);
            uint32_t t2 = DWT_CYCCNT;
            c_feat = t1 - t0; c_model = t2 - t1;
            assess_from_proba(score_to_proba(p, GBT_OP_THR), &sev, &risk, &cls, &hz);
        } else {
            memset(f, 0, sizeof f);
        }
        frame_assess(frame, seq, sev, cls, risk, hz);
        put_n(frame, 8); put_n(&p, 4); put_n(&c_feat, 4); put_n(&c_model, 4); put(flags); put_n(f, sizeof f);
        GPIOA_ODR ^= 1u << 5;
    }
}
