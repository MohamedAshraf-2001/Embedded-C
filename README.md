# Bare-Metal STM32F103C8 — From Zero to Blinking LED
### A complete tutorial: startup.s · linker_script.ld · main.c · toolchain

---

## Table of Contents
1. [What "bare-metal" actually means](#1-what-bare-metal-actually-means)
2. [The STM32F103C8 Memory Map](#2-the-stm32f103c8-memory-map)
3. [Toolchain installation](#3-toolchain-installation)
4. [Project structure](#4-project-structure)
5. [The Linker Script — linker_script.ld](#5-the-linker-script--linker_scriptld)
6. [The Startup File — startup.s](#6-the-startup-file--startups)
7. [The Application — main.c](#7-the-application--mainc)
8. [The Makefile — build system](#8-the-makefile--build-system)
9. [Building step-by-step](#9-building-step-by-step)
10. [Reading the build output](#10-reading-the-build-output)
11. [Flashing to hardware](#11-flashing-to-hardware)
12. [Common errors and fixes](#12-common-errors-and-fixes)
13. [Concept map](#13-concept-map)

---

## 1. What "bare-metal" actually means

When you use a normal C project on a PC, an enormous amount of invisible
machinery runs *before* `main()`:
- The OS kernel loads your program into RAM
- The C runtime (`crt0`) zeroes your globals and calls constructors
- The dynamic linker resolves shared library symbols

On an STM32, **none of that exists**. When you press reset:

```
Power / Reset
     │
     ▼
CPU reads address 0x00000000 (aliased from 0x08000000 on FLASH boot)
     ├── Word 0 → loaded into MSP (Main Stack Pointer)
     └── Word 1 → loaded into PC  (Program Counter) = Reset_Handler
                      │
                      ▼
               Our startup.s code runs:
                 1. copy .data  (Flash → RAM)
                 2. zero  .bss  (RAM)
                 3. call  main()
```

We must supply both the **vector table** (so the CPU knows where to jump)
and the **startup code** (so C's assumptions about global variables hold).

---

## 2. The STM32F103C8 Memory Map

Understanding the address map is the foundation for everything else.

```
Address         Region          Size    Contents
──────────────────────────────────────────────────────────────
0x0000_0000   Boot alias        —       Mirrors Flash or SRAM (BOOT pins)
0x0800_0000   Internal Flash   64 KB    Code + rodata + .data initial values
0x0800_FFFF   Flash end
...
0x2000_0000   Internal SRAM    20 KB    .data (runtime) + .bss + heap + stack
0x2000_4FFF   SRAM end
...
0x4000_0000   APB1 peripherals          TIM2-7, USART2-3, SPI2, I2C1-2, ...
0x4001_0000   APB2 peripherals          AFIO, EXTI, GPIOA-G, USART1, SPI1, ...
0x4002_0000   AHB  peripherals          DMA, RCC, Flash interface, ...
...
0xE000_0000   Cortex-M3 core           SysTick, NVIC, SCB, ITM, ...
```

**Key point:** The first instruction the CPU executes after reset comes
from **Flash at 0x0800_0000**.  That is why the linker script places the
vector table there.

---

## 5. The Linker Script — linker_script.ld

### 5.1 Why it exists

The C toolchain produces object files (`.o`) with *relative* addresses.
The linker script provides the *absolute* address map.

### 5.2 Three key jobs

| Job | Linker script mechanism |
|-----|------------------------|
| Describe physical memory | `MEMORY { }` block |
| Place sections at addresses | `SECTIONS { }` block with `>REGION` |
| Export symbols to startup.s | `_estack = ...`, `_sdata = .` etc. |

### 5.3 The MEMORY block explained

```ld
MEMORY
{
    FLASH (rx)  : ORIGIN = 0x08000000, LENGTH = 64K
    RAM   (xrw) : ORIGIN = 0x20000000, LENGTH = 20K
}
```

`rx` and `xrw` are attribute hints to the linker for sanity checking:
- `r` = readable, `w` = writable, `x` = executable.

### 5.4 VMA vs LMA — the most important concept

Every section has two addresses:

```
LMA (Load Memory Address)  = where bytes are stored in the image (Flash)
VMA (Virtual Memory Address) = where bytes are accessed at runtime
```

For `.text` and `.rodata`: **LMA == VMA** (code runs directly from Flash).

For `.data` (initialised globals): **LMA ≠ VMA**:
```
Flash (LMA):  [_sidata ........ initial values .......]
                     ↑ startup.s reads from here
RAM   (VMA):  [_sdata ......... _edata]
                     ↑ C code reads/writes here
```

The linker script notation:
```ld
.data :
{
    _sdata = .;     /* VMA start */
    *(.data)
    _edata = .;     /* VMA end   */
} >RAM AT>FLASH
/*  ↑VMA    ↑LMA */
```

`_sidata = LOADADDR(.data)` gives us the LMA start that startup.s uses.

### 5.5 Section placement order matters

```
Flash (0x08000000):
┌─────────────────────┐
│  .isr_vector        │ ← MUST be first (CPU reads word[0] and word[1] here)
│  .text              │
│  .rodata            │
│  .init/.fini arrays │
│  .data  (LMA copy)  │ ← initial values live here
└─────────────────────┘

RAM (0x20000000):
┌─────────────────────┐
│  .data  (VMA)       │ ← startup copies from Flash LMA to here
│  .bss               │ ← startup zeroes this
│  heap               │ ← grows upward (malloc)
│  ...                │
│  stack              │ ← grows downward from _estack
└─────────────────────┘ ← _estack = 0x20005000 (top of 20 KB RAM)
```

---

## 6. The Startup File — startup.s

### 6.1 Purpose

`startup.s` is the *first code the CPU executes*.  It has three jobs:
1. Place the vector table at address 0
2. Copy initialised globals from Flash to RAM
3. Zero uninitialised globals, then jump to `main()`

### 6.2 Vector table anatomy

```asm
g_pfnVectors:
    .word  _estack          ← Word[0]: CPU loads this into MSP
    .word  Reset_Handler    ← Word[1]: CPU jumps here on reset
    .word  NMI_Handler      ← Word[2]: Non-maskable interrupt
    .word  HardFault_Handler← Word[3]: All fault types
    ...
```

On Cortex-M3, the least-significant bit of every handler address must
be **1** to indicate Thumb mode.  GNU assembler sets this automatically
when you declare the symbol with `.thumb_set` or `.type func, %function`.

### 6.3 Reset_Handler step by step

```
Reset_Handler:

  STEP 1 — Copy .data from Flash to RAM
  ┌─────────────────────────────────────────────────────┐
  │  r0 = _sdata   (RAM destination start)              │
  │  r1 = _edata   (RAM destination end)                │
  │  r2 = _sidata  (Flash LMA of .data — source)        │
  │  r3 = 0        (byte offset)                        │
  │                                                     │
  │  loop:                                              │
  │    load  r4, [r2 + r3]   ← read from Flash          │
  │    store r4, [r0 + r3]   ← write to RAM             │
  │    r3 += 4                                          │
  │    if (r0 + r3 < r1) goto loop                      │
  └─────────────────────────────────────────────────────┘

  STEP 2 — Zero .bss
  ┌─────────────────────────────────────────────────────┐
  │  r2 = _sbss   (RAM start of .bss)                   │
  │  r4 = _ebss   (RAM end   of .bss)                   │
  │  r3 = 0                                             │
  │                                                     │
  │  loop:                                              │
  │    store 0, [r2]                                    │
  │    r2 += 4                                          │
  │    if (r2 < r4) goto loop                           │
  └─────────────────────────────────────────────────────┘

  STEP 3
  ┌─────────────────────────────────────────────────────┐
  │  bl main    ← call main(), which should never return│
  │  b  .       ← infinite loop safety net             │
  └─────────────────────────────────────────────────────┘
```

### 6.4 Weak aliases

```asm
    .weak  TIM2_IRQHandler
    .thumb_set TIM2_IRQHandler, Default_Handler
```

This means:
- If your application defines `TIM2_IRQHandler` in a `.c` file → that
  definition is used (the `.weak` version is discarded).
- If you don't define it → it silently aliases to `Default_Handler`
  (an infinite loop), which at least prevents the CPU from jumping
  to a garbage address.

---

## 7. The Application — main.c

### 7.1 Why no `#include <stm32f1xx.h>`?

In a bare-metal tutorial we access peripherals **directly by address** to
see exactly what happens under the hood.  In production code you would
use CMSIS headers or HAL, which are just pre-written versions of the same
pointer arithmetic.

### 7.2 Enabling a GPIO — the mandatory steps

```
Step 1: Enable the peripheral clock in RCC
        RCC_APB2ENR |= RCC_APB2ENR_IOPCEN;
              ↑ Without this, all GPIOC register writes are silently ignored

Step 2: Configure the pin mode in GPIOx_CRH / GPIOx_CRL
        GPIOC_CRH &= ~(0xF << 20);  // clear CNF13 + MODE13
        GPIOC_CRH |=  (0x1 << 20);  // MODE=01 (output 10MHz), CNF=00 (push-pull)

Step 3: Drive the pin in GPIOx_ODR or GPIOx_BSRR
        GPIOC_BSRR = (1 << 29);   // Reset PC13 → LOW  → LED ON
        GPIOC_BSRR = (1 << 13);   // Set   PC13 → HIGH → LED OFF
```

### 7.3 Why use BSRR instead of ODR?

`ODR` (Output Data Register) is a read-modify-write operation:
```c
GPIOC_ODR |= (1 << 13);   // read → OR → write  (3 bus cycles, not atomic)
```
`BSRR` (Bit Set/Reset Register) is an **atomic single-write**:
```c
GPIOC_BSRR = (1 << 13);   // set   PC13 in one write (16 high bits = reset)
GPIOC_BSRR = (1 << 29);   // reset PC13 in one write (bits 16-31 = reset side)
```
In an interrupt-driven system, using `ODR` risks a race condition;
`BSRR` is always the correct choice.

### 7.4 Blue Pill LED is active-LOW

The onboard LED on the Blue Pill is connected between PC13 and VCC.
```
VCC ─── LED ─── PC13

PC13 HIGH → no voltage across LED → LED OFF
PC13 LOW  → current flows        → LED ON
```

---

## 8. The Makefile — build system

### 8.1 Toolchain flags explained

| Flag | Purpose |
|------|---------|
| `-mcpu=cortex-m3` | Target the Cortex-M3 instruction set |
| `-mthumb` | Emit Thumb-2 instructions (required for M-series) |
| `-mfloat-abi=soft` | Software floating-point (no FPU on M3) |
| `-ffunction-sections` | Each function in its own section (enables GC) |
| `-fdata-sections` | Each variable in its own section (enables GC) |
| `-Wl,--gc-sections` | Linker removes unused sections |
| `-nostartfiles` | Skip crt0.o — we supply startup.s |
| `-nostdlib` | Skip automatic standard library linking |
| `-ffreestanding` | No hosted C runtime expected |

### 8.2 Output files

| File | Use |
|------|-----|
| `.elf` | ELF binary — used by debuggers, objdump, GDB |
| `.bin` | Raw bytes starting at 0x08000000 — flash with openocd/st-flash |
| `.hex` | Intel HEX — used by ST-Link Utility, STM32CubeProgrammer |
| `.map` | Linker map — shows every symbol's address and section |

---

## 9. Building step-by-step

### 9.1 Install the toolchain

**Ubuntu / Debian:**
```bash
sudo apt update
sudo apt install gcc-arm-none-eabi binutils-arm-none-eabi
```

**macOS (Homebrew):**
```bash
brew install --cask gcc-arm-embedded
```

**Windows:**
Download the installer from https://developer.arm.com/downloads/-/arm-gnu-toolchain-downloads
and add the `bin/` directory to `PATH`.

Verify:
```bash
arm-none-eabi-gcc --version
# arm-none-eabi-gcc 13.x.x ...
```

### 9.2 Build the project

```bash
# Clone / place files in the project directory then:
cd stm32_blink/
make
```

Expected output:
```
arm-none-eabi-gcc -mcpu=cortex-m3 -mthumb -mfloat-abi=soft -c src/startup.s -o build/startup.o
arm-none-eabi-gcc -mcpu=cortex-m3 -mthumb ... -c src/main.c -o build/main.o
arm-none-eabi-gcc build/startup.o build/main.o ... -o build/stm32_blink.elf
arm-none-eabi-objcopy -O binary build/stm32_blink.elf build/stm32_blink.bin
arm-none-eabi-objcopy -O ihex   build/stm32_blink.elf build/stm32_blink.hex

=== Section sizes ===
build/stm32_blink.elf  :
section             size      addr
.isr_vector          284  134217728    ← 71 vector entries × 4 bytes
.text                120  134218012    ← our code
.bss                   0  536870912
Total                404
```

### 9.3 Inspect the binary (for learning)

```bash
# Disassemble the ELF with source interleaved:
make dump

# Or manually:
arm-none-eabi-objdump -d -S build/stm32_blink.elf

# Inspect the vector table:
arm-none-eabi-objdump -s -j .isr_vector build/stm32_blink.elf

# Read the map file:
cat build/stm32_blink.map | grep -E "(\.text|\.data|\.bss)"
```

---

## 10. Reading the build output

### 10.1 The map file

Open `build/stm32_blink.map` and look for:

```
.isr_vector     0x0000000008000000      0x11c
                0x0000000008000000      . = ALIGN (0x4)
 *(.isr_vector)
 .isr_vector    0x0000000008000000      0x11c startup.o
                0x0000000008000000      g_pfnVectors

.text           0x000000000800011c       0x78
```

This confirms the vector table is at `0x0800_0000` and `.text` follows.

### 10.2 Checking the vector table values

```bash
arm-none-eabi-objdump -s -j .isr_vector build/stm32_blink.elf
```

Output (first few words):
```
Contents of section .isr_vector:
 8000000 00500020 9d010008 ...
          ↑        ↑
          │        └─ Reset_Handler address = 0x0800019D
          │             (0x9d010008 in little-endian = 0x0800019D)
          │             Note: LSBit=1 → Thumb mode ✓
          └─ _estack = 0x20005000
              (0x00500020 in little-endian = 0x20005000) ✓
```

---

## 11. Flashing to hardware

### 11.1 Using OpenOCD (recommended, cross-platform)

Install:
```bash
# Ubuntu
sudo apt install openocd

# macOS
brew install open-ocd
```

Flash:
```bash
make flash
```

Or manually:
```bash
openocd \
  -f interface/stlink-v2.cfg \
  -f target/stm32f1x.cfg \
  -c "program build/stm32_blink.bin verify reset exit 0x08000000"
```

### 11.2 Using st-flash (open-source ST-Link tool)

```bash
# Install
sudo apt install stlink-tools    # Ubuntu
brew install stlink              # macOS

# Flash
st-flash write build/stm32_blink.bin 0x08000000

# Verify and reset
st-flash --reset write build/stm32_blink.bin 0x08000000
```

### 11.3 Using STM32CubeProgrammer (GUI, Windows/Linux/macOS)

1. Connect ST-Link V2 to Blue Pill SWD pins (SWDIO, SWDCLK, GND, 3.3V)
2. Open STM32CubeProgrammer → Connect (ST-LINK, SWD, 4 MHz)
3. Open file → select `build/stm32_blink.hex`
4. Click Download → Start Programming
5. Hardware Reset

### 11.4 Blue Pill SWD wiring

```
ST-Link V2 Pin    Blue Pill Pin
─────────────────────────────────
SWDIO    ──────── PA13 (SWDIO)
SWDCLK   ──────── PA14 (SWDCLK)
GND      ──────── GND
3.3V     ──────── 3.3V  (do NOT use 5V)
```

---

## 12. Common errors and fixes

| Error | Cause | Fix |
|-------|-------|-----|
| `undefined reference to 'main'` | main.c not in SRCS | Add `src/main.c` to Makefile SRCS |
| `region 'FLASH' overflowed` | Code too large for 64 KB | Enable `-Os`, remove unused code |
| `region 'RAM' overflowed` | Globals + stack > 20 KB | Reduce `_Min_Stack_Size`, audit globals |
| LED never blinks | IOPCEN not set | Confirm `RCC_APB2ENR |= (1<<4)` runs first |
| LED stuck ON or OFF | Active-low confused | Blue Pill LED is ON when PC13=LOW |
| `HardFault` at startup | Corrupt vector table or LMA mismatch | Verify `.isr_vector` is first in FLASH |
| openocd: `Error: couldn't bind...` | Another openocd process running | `pkill openocd` then retry |
| `program failed to verify` | Binary mismatch | `st-flash erase` then re-flash |

---

## 13. Concept map

```
   ┌────────────────────────────────────────────────────────────┐
   │                   BUILD PIPELINE                           │
   │                                                            │
   │  main.c ──[gcc -c]──► main.o     ┐                        │
   │                                  ├──[gcc + ld]──► .elf    │
   │  startup.s ──[gcc -c]──► startup.o ┘      │               │
   │               ▲                            │               │
   │               │                            ▼               │
   │  linker_script.ld ────────────────► memory layout          │
   │                                            │               │
   │                                    ┌───────┴──────┐        │
   │                               [objcopy]       [objcopy]    │
   │                                    │               │        │
   │                                   .bin           .hex      │
   │                                    │               │        │
   │                               [st-flash]   [CubeProg]      │
   │                                    │               │        │
   │                              STM32 Flash ◄──────────┘       │
   └────────────────────────────────────────────────────────────┘

   ┌────────────────────────────────────────────────────────────┐
   │                   BOOT SEQUENCE                            │
   │                                                            │
   │  RESET → CPU reads 0x08000000                             │
   │               Word[0] → MSP = 0x20005000  (_estack)       │
   │               Word[1] → PC  = Reset_Handler               │
   │                              │                            │
   │                    ┌─────────▼──────────┐                 │
   │                    │   startup.s         │                 │
   │                    │  1. copy .data      │                 │
   │                    │  2. zero  .bss      │                 │
   │                    │  3. call  main()    │                 │
   │                    └─────────┬──────────┘                 │
   │                              │                            │
   │                    ┌─────────▼──────────┐                 │
   │                    │   main.c            │                 │
   │                    │  1. enable GPIOC clk│                 │
   │                    │  2. configure PC13  │                 │
   │                    │  3. toggle LED loop │                 │
   │                    └─────────────────────┘                 │
   └────────────────────────────────────────────────────────────┘
```

---

*End of tutorial. All files are in the project archive.*
