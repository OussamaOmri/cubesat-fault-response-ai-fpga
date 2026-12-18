/* Step 2: clock to 72 MHz, USART2 on the ST-Link virtual COM port (PA2 = TX, PA3 = RX), echo every byte back.
   Plain register writes, no library. Prints a banner with the clock it really got. */
#include <stdint.h>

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
static void puts_(const char *s) { while (*s) put(*s++); }
static void put_dec(uint32_t v)
{
    char b[11]; int n = 0;
    do { b[n++] = (char)('0' + v % 10); v /= 10; } while (v);
    while (n) put(b[--n]);
}

int main(void)
{
    uint32_t cpu = clock_init();
    RCC_APB2ENR |= 1u << 2;                              /* GPIOA clock */
    RCC_APB1ENR |= 1u << 17;                             /* USART2 clock */
    GPIOA_CRL = (GPIOA_CRL & ~(0xFu << 8) & ~(0xFu << 20)) | (0xAu << 8) | (0x2u << 20);   /* PA2 alternate push-pull, PA5 LED */
    USART2_BRR = ((cpu / 2) + BAUD / 2) / BAUD;          /* APB1 = cpu / 2 */
    USART2_CR1 = (1u << 13) | (1u << 3) | (1u << 2);     /* UE, TE, RE */

    puts_("F103 ready, cpu clock "); put_dec(cpu); puts_(" Hz\r\n");
    for (;;) {
        if (USART2_SR & (1u << 5)) {                     /* RXNE: a byte arrived */
            put((char)USART2_DR);
            GPIOA_ODR ^= 1u << 5;                        /* LED toggles on every byte */
        }
    }
}
