/*
 * main.c — Bare-metal LED blink for STM32F103C8 (Blue Pill)
 *
 * Hardware target:
 *   Board  : STM32F103C8T6 "Blue Pill"
 *   LED    : Onboard LED on PC13 (active LOW — LED ON when pin is LOW)
 *
 * Technique: Direct register access — no HAL, no CMSIS header files.
 *
 * ═══════════════════════════════════════════════════════════════════
 *  PERIPHERAL REGISTER MAP (from RM0008, chapter 9 & 7)
 * ═══════════════════════════════════════════════════════════════════
 *
 *  RCC (Reset and Clock Control) base : 0x4002_1000
 *    RCC_APB2ENR offset 0x18 : enables clocks to GPIO ports
 *      bit 4 = IOPCEN  (GPIO Port C clock enable)
 *
 *  GPIOC base : 0x4001_1000
 *    GPIOC_CRH  offset 0x04 : configuration register for pins 8–15
 *      bits [23:20] = CNF13[1:0] | MODE13[1:0]
 *        MODE = 01 → Output, max 10 MHz
 *        CNF  = 00 → General-purpose push-pull output
 *    GPIOC_ODR  offset 0x0C : output data register
 *      bit 13 = value driven on PC13
 *    GPIOC_BSRR offset 0x10 : bit set/reset register
 *      writing 1 to bit 13      → sets PC13 HIGH (LED OFF on Blue Pill)
 *      writing 1 to bit (13+16) → resets PC13 LOW (LED ON  on Blue Pill)
 */

#include <stdint.h>

/* ── Register base addresses ──────────────────────────────────── */
#define RCC_BASE    0x40021000UL
#define GPIOC_BASE  0x40011000UL

/* ── RCC registers ────────────────────────────────────────────── */
#define RCC_APB2ENR  (*(volatile uint32_t *)(RCC_BASE + 0x18))

/* ── GPIOC registers ──────────────────────────────────────────── */
#define GPIOC_CRH    (*(volatile uint32_t *)(GPIOC_BASE + 0x04))
#define GPIOC_ODR    (*(volatile uint32_t *)(GPIOC_BASE + 0x0C))
#define GPIOC_BSRR   (*(volatile uint32_t *)(GPIOC_BASE + 0x10))

/* ── Bit definitions ──────────────────────────────────────────── */
#define RCC_APB2ENR_IOPCEN   (1UL << 4)   /* GPIOC clock enable bit        */
#define LED_PIN              13            /* PC13                          */
#define LED_SET_BIT          (1UL << LED_PIN)       /* BSRR: set PC13 HIGH   */
#define LED_RESET_BIT        (1UL << (LED_PIN + 16))/* BSRR: reset PC13 LOW  */

/* ──────────────────────────────────────────────────────────────── */

static void gpio_init(void)
{
    /*
     * 1. Enable GPIOC peripheral clock via RCC_APB2ENR.
     *    Without the clock, writes to GPIOC registers are ignored.
     */
    RCC_APB2ENR |= RCC_APB2ENR_IOPCEN;

    /*
     * 2. Configure PC13 as a general-purpose push-pull output at 10 MHz.
     *
     *    GPIOC_CRH controls pins 8–15.
     *    Each pin occupies 4 bits: [CNF1|CNF0|MODE1|MODE0]
     *    PC13 occupies bits [23:20].
     *
     *    We want:
     *      MODE13 = 01 (output, 10 MHz max)
     *      CNF13  = 00 (push-pull)
     *    → combined nibble = 0b0001 = 0x1
     *
     *    Procedure:
     *      a) Clear the 4 bits for pin 13
     *      b) OR in our configuration nibble
     */
    GPIOC_CRH &= ~(0xFUL << 20);   /* clear CNF13 and MODE13 */
    GPIOC_CRH |=  (0x1UL << 20);   /* MODE13=01, CNF13=00    */
}


/*
 * delay() — crude software busy-wait loop.
 *
 * At 8 MHz (HSI, no PLL), each iteration takes roughly 4 clock cycles.
 * 1,000,000 iterations ≈ 500 ms.  This is approximate; use a timer
 * peripheral for precision timing in a real application.
 *
 * The 'volatile' on the counter prevents the compiler from optimising
 * the loop away (it would otherwise notice that the loop has no
 * observable side effects and delete it entirely).
 */
static void delay(volatile uint32_t count)
{
    while (count--)
    {
        __asm__ volatile ("nop"); /* one NOP keeps the loop body from being empty */
    }
}


int main(void)
{
    gpio_init();

    while (1)
    {
        /* Turn LED ON  → drive PC13 LOW (active-low LED) */
        GPIOC_BSRR = LED_RESET_BIT;
        delay(500000);

        /* Turn LED OFF → drive PC13 HIGH */
        GPIOC_BSRR = LED_SET_BIT;
        delay(500000);
    }

    /* Never reached — but keeps the compiler happy */
    return 0;
}
