/*
 * startup.s — Bare-metal startup file for STM32F103C8 (Cortex-M3)
 *
 * WHAT THIS FILE DOES (in order):
 *   1. Defines the initial stack pointer
 *   2. Defines the vector table (Reset, NMI, HardFault, etc.)
 *   3. Implements Reset_Handler: copies .data from Flash → RAM,
 *      zeroes .bss, then calls main()
 *
 * ASSEMBLER DIRECTIVES CHEAT-SHEET
 *   .syntax unified   → ARM Unified Assembly Language (UAL); required for Thumb-2
 *   .cpu cortex-m3    → tells the assembler which CPU extensions are legal
 *   .thumb            → emit Thumb (16/32-bit) instructions, not classic 32-bit ARM
 *   .section NAME     → switch to the named output section
 *   .global SYM       → make SYM visible to the linker (like "extern" in C)
 *   .weak SYM         → define SYM but allow it to be overridden by another TU
 *   .word VALUE       → emit a 32-bit word (4 bytes) at current location
 *   .type SYM, %func  → mark SYM as a function (helps debuggers)
 *   .size SYM, .-SYM  → record symbol size = current_addr − start_addr
 */

    .syntax unified
    .cpu    cortex-m3
    .thumb

/* ──────────────────────────────────────────────────────────────
 * SECTION: .isr_vector  (placed at address 0x0800_0000 by linker)
 *
 * The Cortex-M3 hardware reads the first two words from address 0:
 *   Word 0 → initial Main Stack Pointer (MSP) value
 *   Word 1 → address of Reset_Handler (bit-0 must be 1 = Thumb mode)
 *
 * Every remaining slot is an exception / IRQ handler address.
 * We use .weak aliases so that any handler not defined by the
 * application silently falls through to Default_Handler.
 * ────────────────────────────────────────────────────────────── */
    .section .isr_vector, "a", %progbits
    /* "a" = allocatable; "progbits" = contains actual data */
    .type  g_pfnVectors, %object

g_pfnVectors:
    /* ── Core system exceptions ─────────────────────────────── */
    .word  _estack              /* 0x00: Initial stack pointer (top of RAM) */
    .word  Reset_Handler        /* 0x04: Reset                              */
    .word  NMI_Handler          /* 0x08: Non-Maskable Interrupt             */
    .word  HardFault_Handler    /* 0x0C: Hard Fault                         */
    .word  MemManage_Handler    /* 0x10: MPU Fault (Cortex-M3 has MPU)      */
    .word  BusFault_Handler     /* 0x14: Bus Fault                          */
    .word  UsageFault_Handler   /* 0x18: Usage Fault                        */
    .word  0                    /* 0x1C: Reserved                           */
    .word  0                    /* 0x20: Reserved                           */
    .word  0                    /* 0x24: Reserved                           */
    .word  0                    /* 0x28: Reserved                           */
    .word  SVC_Handler          /* 0x2C: SVCall (used by RTOS)              */
    .word  DebugMon_Handler     /* 0x30: Debug Monitor                      */
    .word  0                    /* 0x34: Reserved                           */
    .word  PendSV_Handler       /* 0x38: Pendable SVC (used by RTOS)        */
    .word  SysTick_Handler      /* 0x3C: System Tick Timer                  */

    /* ── STM32F103 peripheral (NVIC) interrupts ──────────────── */
    /* Only the first few are listed; add more as needed.         */
    .word  WWDG_IRQHandler          /* IRQ0:  Window Watchdog                */
    .word  PVD_IRQHandler           /* IRQ1:  PVD through EXTI               */
    .word  TAMPER_IRQHandler        /* IRQ2:  Tamper                         */
    .word  RTC_IRQHandler           /* IRQ3:  RTC global                     */
    .word  FLASH_IRQHandler         /* IRQ4:  Flash global                   */
    .word  RCC_IRQHandler           /* IRQ5:  RCC global                     */
    .word  EXTI0_IRQHandler         /* IRQ6:  EXTI Line 0                    */
    .word  EXTI1_IRQHandler         /* IRQ7:  EXTI Line 1                    */
    .word  EXTI2_IRQHandler         /* IRQ8:  EXTI Line 2                    */
    .word  EXTI3_IRQHandler         /* IRQ9:  EXTI Line 3                    */
    .word  EXTI4_IRQHandler         /* IRQ10: EXTI Line 4                    */
    .word  DMA1_Channel1_IRQHandler /* IRQ11                                 */
    .word  DMA1_Channel2_IRQHandler /* IRQ12                                 */
    .word  DMA1_Channel3_IRQHandler /* IRQ13                                 */
    .word  DMA1_Channel4_IRQHandler /* IRQ14                                 */
    .word  DMA1_Channel5_IRQHandler /* IRQ15                                 */
    .word  DMA1_Channel6_IRQHandler /* IRQ16                                 */
    .word  DMA1_Channel7_IRQHandler /* IRQ17                                 */
    .word  ADC1_2_IRQHandler        /* IRQ18                                 */
    .word  USB_HP_CAN1_TX_IRQHandler  /* IRQ19                               */
    .word  USB_LP_CAN1_RX0_IRQHandler /* IRQ20                               */
    .word  CAN1_RX1_IRQHandler      /* IRQ21                                 */
    .word  CAN1_SCE_IRQHandler      /* IRQ22                                 */
    .word  EXTI9_5_IRQHandler       /* IRQ23                                 */
    .word  TIM1_BRK_IRQHandler      /* IRQ24                                 */
    .word  TIM1_UP_IRQHandler       /* IRQ25                                 */
    .word  TIM1_TRG_COM_IRQHandler  /* IRQ26                                 */
    .word  TIM1_CC_IRQHandler       /* IRQ27                                 */
    .word  TIM2_IRQHandler          /* IRQ28                                 */
    .word  TIM3_IRQHandler          /* IRQ29                                 */
    .word  TIM4_IRQHandler          /* IRQ30                                 */
    .word  I2C1_EV_IRQHandler       /* IRQ31                                 */
    .word  I2C1_ER_IRQHandler       /* IRQ32                                 */
    .word  I2C2_EV_IRQHandler       /* IRQ33                                 */
    .word  I2C2_ER_IRQHandler       /* IRQ34                                 */
    .word  SPI1_IRQHandler          /* IRQ35                                 */
    .word  SPI2_IRQHandler          /* IRQ36                                 */
    .word  USART1_IRQHandler        /* IRQ37                                 */
    .word  USART2_IRQHandler        /* IRQ38                                 */
    .word  USART3_IRQHandler        /* IRQ39                                 */
    .word  EXTI15_10_IRQHandler     /* IRQ40                                 */
    .word  RTC_Alarm_IRQHandler     /* IRQ41                                 */
    .word  USBWakeUp_IRQHandler     /* IRQ42                                 */

    .size  g_pfnVectors, .-g_pfnVectors


/* ──────────────────────────────────────────────────────────────
 * SECTION: .text  (executable code in Flash)
 * ────────────────────────────────────────────────────────────── */
    .section .text.Reset_Handler
    .type   Reset_Handler, %function
    .global Reset_Handler

Reset_Handler:
/*
 * STEP 1 — Copy initialised data (.data) from Flash to RAM
 *
 * The linker script exposes three symbols:
 *   _sidata : source start in Flash (Load Memory Address of .data)
 *   _sdata  : destination start in RAM
 *   _edata  : destination end   in RAM
 *
 * We loop while (dest < _edata), copying word-by-word.
 */
    ldr  r0, =_sdata        /* r0 = destination (RAM start)              */
    ldr  r1, =_edata        /* r1 = destination end                      */
    ldr  r2, =_sidata       /* r2 = source (Flash LMA of .data section)  */
    movs r3, #0             /* r3 = 0 (byte offset)                      */
    b    LoopCopyDataInit

CopyDataInit:
    ldr  r4, [r2, r3]       /* load word from Flash                      */
    str  r4, [r0, r3]       /* store word to RAM                         */
    adds r3, r3, #4         /* advance offset by 4 bytes                 */

LoopCopyDataInit:
    adds r4, r0, r3         /* r4 = current dest address                 */
    cmp  r4, r1             /* compare with end of .data in RAM          */
    bcc  CopyDataInit       /* if (r4 < _edata) keep copying             */

/*
 * STEP 2 — Zero-initialise .bss (uninitialised globals/statics)
 *
 * The C standard guarantees all uninitialised globals are zero.
 * We manually zero them because Flash contains garbage at these addresses.
 *
 *   _sbss : start of .bss in RAM
 *   _ebss : end   of .bss in RAM
 */
    ldr  r2, =_sbss
    ldr  r4, =_ebss
    movs r3, #0
    b    LoopFillZerobss

FillZerobss:
    str  r3, [r2]           /* store zero at current address             */
    adds r2, r2, #4         /* advance by 4 bytes                        */

LoopFillZerobss:
    cmp  r2, r4             /* compare current with end of .bss          */
    bcc  FillZerobss        /* if (r2 < _ebss) keep zeroing              */

/*
 * STEP 3 — Call main()
 *
 * main() should never return in a bare-metal system.
 * The infinite loop below is a safety net in case it does.
 */
    bl   main               /* branch-and-link to main()                 */

LoopForever:
    b    LoopForever         /* should never reach here                   */

    .size Reset_Handler, .-Reset_Handler


/* ──────────────────────────────────────────────────────────────
 * DEFAULT HANDLER — catches any unimplemented exception/IRQ.
 * All specific handler names below are aliased here with .weak,
 * so they can be overridden by defining the same function in C.
 * ────────────────────────────────────────────────────────────── */
    .section .text.Default_Handler, "ax", %progbits

Default_Handler:
Infinite_Loop:
    b  Infinite_Loop        /* spin forever (good for fault debugging)   */
    .size Default_Handler, .-Default_Handler

/* ── Weak aliases: any unhandled exception → Default_Handler ── */
    .weak  NMI_Handler
    .thumb_set NMI_Handler, Default_Handler

    .weak  HardFault_Handler
    .thumb_set HardFault_Handler, Default_Handler

    .weak  MemManage_Handler
    .thumb_set MemManage_Handler, Default_Handler

    .weak  BusFault_Handler
    .thumb_set BusFault_Handler, Default_Handler

    .weak  UsageFault_Handler
    .thumb_set UsageFault_Handler, Default_Handler

    .weak  SVC_Handler
    .thumb_set SVC_Handler, Default_Handler

    .weak  DebugMon_Handler
    .thumb_set DebugMon_Handler, Default_Handler

    .weak  PendSV_Handler
    .thumb_set PendSV_Handler, Default_Handler

    .weak  SysTick_Handler
    .thumb_set SysTick_Handler, Default_Handler

    /* Peripheral IRQ weak aliases */
    .weak  WWDG_IRQHandler
    .thumb_set WWDG_IRQHandler, Default_Handler

    .weak  PVD_IRQHandler
    .thumb_set PVD_IRQHandler, Default_Handler

    .weak  TAMPER_IRQHandler
    .thumb_set TAMPER_IRQHandler, Default_Handler

    .weak  RTC_IRQHandler
    .thumb_set RTC_IRQHandler, Default_Handler

    .weak  FLASH_IRQHandler
    .thumb_set FLASH_IRQHandler, Default_Handler

    .weak  RCC_IRQHandler
    .thumb_set RCC_IRQHandler, Default_Handler

    .weak  EXTI0_IRQHandler
    .thumb_set EXTI0_IRQHandler, Default_Handler

    .weak  EXTI1_IRQHandler
    .thumb_set EXTI1_IRQHandler, Default_Handler

    .weak  EXTI2_IRQHandler
    .thumb_set EXTI2_IRQHandler, Default_Handler

    .weak  EXTI3_IRQHandler
    .thumb_set EXTI3_IRQHandler, Default_Handler

    .weak  EXTI4_IRQHandler
    .thumb_set EXTI4_IRQHandler, Default_Handler

    .weak  DMA1_Channel1_IRQHandler
    .thumb_set DMA1_Channel1_IRQHandler, Default_Handler

    .weak  DMA1_Channel2_IRQHandler
    .thumb_set DMA1_Channel2_IRQHandler, Default_Handler

    .weak  DMA1_Channel3_IRQHandler
    .thumb_set DMA1_Channel3_IRQHandler, Default_Handler

    .weak  DMA1_Channel4_IRQHandler
    .thumb_set DMA1_Channel4_IRQHandler, Default_Handler

    .weak  DMA1_Channel5_IRQHandler
    .thumb_set DMA1_Channel5_IRQHandler, Default_Handler

    .weak  DMA1_Channel6_IRQHandler
    .thumb_set DMA1_Channel6_IRQHandler, Default_Handler

    .weak  DMA1_Channel7_IRQHandler
    .thumb_set DMA1_Channel7_IRQHandler, Default_Handler

    .weak  ADC1_2_IRQHandler
    .thumb_set ADC1_2_IRQHandler, Default_Handler

    .weak  USB_HP_CAN1_TX_IRQHandler
    .thumb_set USB_HP_CAN1_TX_IRQHandler, Default_Handler

    .weak  USB_LP_CAN1_RX0_IRQHandler
    .thumb_set USB_LP_CAN1_RX0_IRQHandler, Default_Handler

    .weak  CAN1_RX1_IRQHandler
    .thumb_set CAN1_RX1_IRQHandler, Default_Handler

    .weak  CAN1_SCE_IRQHandler
    .thumb_set CAN1_SCE_IRQHandler, Default_Handler

    .weak  EXTI9_5_IRQHandler
    .thumb_set EXTI9_5_IRQHandler, Default_Handler

    .weak  TIM1_BRK_IRQHandler
    .thumb_set TIM1_BRK_IRQHandler, Default_Handler

    .weak  TIM1_UP_IRQHandler
    .thumb_set TIM1_UP_IRQHandler, Default_Handler

    .weak  TIM1_TRG_COM_IRQHandler
    .thumb_set TIM1_TRG_COM_IRQHandler, Default_Handler

    .weak  TIM1_CC_IRQHandler
    .thumb_set TIM1_CC_IRQHandler, Default_Handler

    .weak  TIM2_IRQHandler
    .thumb_set TIM2_IRQHandler, Default_Handler

    .weak  TIM3_IRQHandler
    .thumb_set TIM3_IRQHandler, Default_Handler

    .weak  TIM4_IRQHandler
    .thumb_set TIM4_IRQHandler, Default_Handler

    .weak  I2C1_EV_IRQHandler
    .thumb_set I2C1_EV_IRQHandler, Default_Handler

    .weak  I2C1_ER_IRQHandler
    .thumb_set I2C1_ER_IRQHandler, Default_Handler

    .weak  I2C2_EV_IRQHandler
    .thumb_set I2C2_EV_IRQHandler, Default_Handler

    .weak  I2C2_ER_IRQHandler
    .thumb_set I2C2_ER_IRQHandler, Default_Handler

    .weak  SPI1_IRQHandler
    .thumb_set SPI1_IRQHandler, Default_Handler

    .weak  SPI2_IRQHandler
    .thumb_set SPI2_IRQHandler, Default_Handler

    .weak  USART1_IRQHandler
    .thumb_set USART1_IRQHandler, Default_Handler

    .weak  USART2_IRQHandler
    .thumb_set USART2_IRQHandler, Default_Handler

    .weak  USART3_IRQHandler
    .thumb_set USART3_IRQHandler, Default_Handler

    .weak  EXTI15_10_IRQHandler
    .thumb_set EXTI15_10_IRQHandler, Default_Handler

    .weak  RTC_Alarm_IRQHandler
    .thumb_set RTC_Alarm_IRQHandler, Default_Handler

    .weak  USBWakeUp_IRQHandler
    .thumb_set USBWakeUp_IRQHandler, Default_Handler

/* end of startup.s */
