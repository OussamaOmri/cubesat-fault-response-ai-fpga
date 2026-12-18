/* Step 3: the board receives 8-byte frames from the PC, checks them with the brain's own C code (frame.c, crc8_update),
   and answers every frame with a STATUS frame. It stands in for the FPGA muscle on the serial link only:
   seq_echo = SEQ of the last good frame, err_count = frames that failed the check, state BACKUP (3) after a good
   ASSESS with severity >= 8 and risk >= 128, NORMAL (0) after a good ASSESS below that. No timeouts yet (step 3 sends whole frames). */
#include <stdint.h>
#include "frame.h"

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

#define BAUD 115200u

/* The Nucleo feeds an 8 MHz clock from the ST-Link into the chip (HSE bypass): x9 = 72 MHz.
   If it does not appear, fall back to the internal 8 MHz clock / 2 x16 = 64 MHz. Returns the CPU clock in Hz. */
static uint32_t clock_init(void)
{
    uint32_t t = 200000;
    RCC_CR |= (1u << 16) | (1u << 18);                   /* HSEON, HSEBYP */
    while (!(RCC_CR & (1u << 17)) && --t) {}             /* HSERDY */
    uint32_t hz;
    FLASH_ACR = 0x12;                                    /* prefetch on, 2 wait states (needed above 48 MHz) */
    if (t) { RCC_CFGR = (1u << 16) | (7u << 18) | (4u << 8); hz = 72000000u; }   /* PLL from HSE, x9, APB1 = /2 */
    else   { RCC_CFGR = (14u << 18) | (4u << 8);          hz = 64000000u; }     /* PLL from HSI/2, x16, APB1 = /2 */
    RCC_CR |= 1u << 24;                                  /* PLLON */
    while (!(RCC_CR & (1u << 25))) {}                    /* PLLRDY */
    RCC_CFGR |= 2u;                                      /* system clock = PLL */
    while (((RCC_CFGR >> 2) & 3u) != 2u) {}
    return hz;
}

static void put(char c) { while (!(USART2_SR & (1u << 7))) {} USART2_DR = (uint32_t)c; }
static int frame_ok(const uint8_t f[8])
{
    uint8_t c = 0;
    for (int i = 1; i <= 6; i++) c = crc8_update(c, f[i]);
    return f[0] == 0xA5 && (f[1] == 0x11 || f[1] == 0x12) && c == f[7];
}

int main(void)
{
    uint32_t cpu = clock_init();
    RCC_APB2ENR |= 1u << 2;                              /* GPIOA clock */
    RCC_APB1ENR |= 1u << 17;                             /* USART2 clock */
    GPIOA_CRL = (GPIOA_CRL & ~(0xFu << 8) & ~(0xFu << 20)) | (0xAu << 8) | (0x2u << 20);
    USART2_BRR = ((cpu / 2) + BAUD / 2) / BAUD;
    USART2_CR1 = (1u << 13) | (1u << 3) | (1u << 2);

    uint8_t buf[8], reply[8];
    int n = 0;
    uint8_t seq = 0, state = 0, rails = 0x7, errs = 0;
    for (;;) {
        if (!(USART2_SR & (1u << 5))) continue;          /* wait for a byte */
        uint8_t b = (uint8_t)USART2_DR;
        if (n == 0 && b != 0xA5) continue;               /* hunt for the start byte */
        buf[n++] = b;
        if (n < 8) continue;
        n = 0;
        if (frame_ok(buf)) {
            seq = buf[2];
            if (buf[1] == 0x11) {                        /* ASSESS (a heartbeat leaves the state alone) */
                int alarm = (buf[3] & 0x0F) >= 8 && buf[5] >= 128;
                state = alarm ? 3 : 0; rails = alarm ? 0xB : 0x7;
            }
            GPIOA_ODR ^= 1u << 5;                        /* LED toggles on every good frame */
        } else if (errs < 255) {
            errs++;
        }
        frame_status_build(reply, seq, state, rails, 0, errs);
        for (int i = 0; i < 8; i++) put((char)reply[i]);
    }
}
