/* Step 1: blink the green LED LD2 (PA5) with plain register writes. No library. */
#include <stdint.h>

#define RCC_APB2ENR (*(volatile uint32_t *)0x40021018)
#define GPIOA_CRL   (*(volatile uint32_t *)0x40010800)
#define GPIOA_ODR   (*(volatile uint32_t *)0x4001080C)

int main(void)
{
    RCC_APB2ENR |= 1u << 2;                         /* clock for GPIO port A */
    GPIOA_CRL = (GPIOA_CRL & ~(0xFu << 20)) | (0x2u << 20);   /* PA5: output, push-pull, 2 MHz */
    for (;;) {
        GPIOA_ODR ^= 1u << 5;                       /* toggle LD2 */
        for (volatile uint32_t i = 0; i < 400000; i++) {}     /* about 0.3 s at the default 8 MHz clock */
    }
}
