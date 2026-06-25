/*
 * linker_script.ld — GNU ld linker script for STM32F103C8 (Blue Pill)
 *
 * STM32F103C8T6 memory:
 *   Flash : 64 KB at 0x08000000  (code + read-only data + .data LMA copy)
 *   SRAM  : 20 KB at 0x20000000  (stack + .data VMA + .bss + heap)
 *
 * SYMBOLS EXPORTED TO startup.s
 *   _estack   — top of SRAM (initial stack pointer value)
 *   _sidata   — LMA (Flash address) of .data initial values
 *   _sdata    — VMA start of .data in SRAM
 *   _edata    — VMA end   of .data in SRAM
 *   _sbss     — start of .bss in SRAM
 *   _ebss     — end   of .bss in SRAM
 *
 * SECTION ORDER IN FLASH (address 0x08000000 upward)
 *   .isr_vector  — vector table MUST be first (CPU reads words 0 & 1 here)
 *   .text        — executable code
 *   .rodata      — string literals, const arrays, etc.
 *   .ARM.extab   — C++ exception unwind tables (empty for pure C; keep for safety)
 *   .ARM.exidx   — C++ exception index (same)
 *   .data (LMA)  — initial values for initialised globals live here in Flash
 *
 * SECTION ORDER IN SRAM (address 0x20000000 upward)
 *   .data  (VMA) — startup.s copies here from Flash LMA
 *   .bss         — startup.s zeroes this region
 *   heap         — grows upward (used by malloc / newlib)
 *   ...
 *   stack        — grows DOWNWARD from _estack (top of SRAM)
 *
 * LINKER SCRIPT LANGUAGE QUICK REFERENCE
 *   MEMORY  { }          — declare named address regions
 *   SECTIONS { }         — place input sections into output sections/regions
 *   KEEP(pattern)        — prevent --gc-sections from discarding matched sections
 *   PROVIDE(sym = expr)  — define sym only if the program doesn't define it
 *   LOADADDR(sect)       — the LMA of an output section
 *   AT>REGION            — override LMA region (store in Flash, run in RAM)
 *   ALIGN(n)             — advance location counter to next n-byte boundary
 *   . (dot)              — current location counter
 */

/* ── Minimum reserved sizes ──────────────────────────────────── */
_Min_Stack_Size = 0x400;    /* 1 KB — increase for deeply-recursive code   */
_Min_Heap_Size  = 0x200;    /* 512 B — increase if you use malloc/newlib    */


/* ══════════════════════════════════════════════════════════════
 * MEMORY — describe the physical address map
 *
 *   FLASH : read (r) + execute (x)         No write permission in Flash
 *   RAM   : read (r) + write (w) + execute (x)   Full access
 * ══════════════════════════════════════════════════════════════ */
MEMORY
{
    FLASH (rx)  : ORIGIN = 0x08000000, LENGTH = 64K
    RAM   (xrw) : ORIGIN = 0x20000000, LENGTH = 20K
}


/* ══════════════════════════════════════════════════════════════
 * SECTIONS — map input sections → output sections → memory regions
 * ══════════════════════════════════════════════════════════════ */
SECTIONS
{
    /* ────────────────────────────────────────────────────────
     * .isr_vector — Cortex-M3 vector table
     *
     * MUST be the very first thing in Flash.
     * On reset the CPU reads:
     *   [0x08000000] → MSP  (= _estack)
     *   [0x08000004] → PC   (= Reset_Handler | 1)
     *
     * KEEP() prevents --gc-sections from removing it
     * (the linker cannot see any C reference to g_pfnVectors).
     * ──────────────────────────────────────────────────────── */
    .isr_vector :
    {
        . = ALIGN(4);
        KEEP(*(.isr_vector))
        . = ALIGN(4);
    } >FLASH


    /* ────────────────────────────────────────────────────────
     * .text — executable code
     *
     * *(.text)         all .text sections from all object files
     * *(.text*)        also .text.Reset_Handler, .text.main, etc.
     *                  (produced by -ffunction-sections)
     * *(.glue_7)       ARM ↔ Thumb interworking veneer (ARM target)
     * *(.glue_7t)      Thumb ↔ ARM interworking veneer
     * ──────────────────────────────────────────────────────── */
    .text :
    {
        . = ALIGN(4);
        *(.text)
        *(.text*)
        *(.glue_7)
        *(.glue_7t)
        *(.eh_frame)

        KEEP(*(.init))
        KEEP(*(.fini))

        . = ALIGN(4);
        _etext = .;         /* end of .text — used by some libraries */
    } >FLASH


    /* ────────────────────────────────────────────────────────
     * .rodata — read-only data (string literals, const arrays)
     * ──────────────────────────────────────────────────────── */
    .rodata :
    {
        . = ALIGN(4);
        *(.rodata)
        *(.rodata*)
        . = ALIGN(4);
    } >FLASH


    /* ────────────────────────────────────────────────────────
     * C++ exception handling tables
     * Empty for a pure-C project; included so C++ can be added
     * later without modifying the linker script.
     * ──────────────────────────────────────────────────────── */
    .ARM.extab :
    {
        *(.ARM.extab* .gnu.linkonce.armextab.*)
    } >FLASH

    .ARM :
    {
        __exidx_start = .;
        *(.ARM.exidx*)
        __exidx_end = .;
    } >FLASH


    /* ────────────────────────────────────────────────────────
     * Constructor / destructor tables
     * __init_array / __fini_array are called by newlib's crt0.
     * KEEP() prevents GC from stripping them.
     * ──────────────────────────────────────────────────────── */
    .preinit_array :
    {
        PROVIDE_HIDDEN(__preinit_array_start = .);
        KEEP(*(.preinit_array*))
        PROVIDE_HIDDEN(__preinit_array_end = .);
    } >FLASH

    .init_array :
    {
        PROVIDE_HIDDEN(__init_array_start = .);
        KEEP(*(SORT(.init_array.*)))
        KEEP(*(.init_array*))
        PROVIDE_HIDDEN(__init_array_end = .);
    } >FLASH

    .fini_array :
    {
        PROVIDE_HIDDEN(__fini_array_start = .);
        KEEP(*(SORT(.fini_array.*)))
        KEEP(*(.fini_array*))
        PROVIDE_HIDDEN(__fini_array_end = .);
    } >FLASH


    /* ────────────────────────────────────────────────────────
     * .data — initialised globals and statics
     *
     * These variables live in TWO places:
     *   LMA (Load Memory Address)  = Flash (the initial value is
     *                                stored here by the linker)
     *   VMA (Virtual Memory Address) = RAM (where C code sees them)
     *
     * The AT>FLASH notation means:
     *   "allocate VMA addresses in RAM, but store the raw bytes
     *    after everything else in FLASH"
     *
     * _sidata  =  LMA start (= LOADADDR(.data))
     *             startup.s reads from here
     * _sdata   =  VMA start in RAM
     * _edata   =  VMA end   in RAM
     *             startup.s writes into [_sdata, _edata)
     * ──────────────────────────────────────────────────────── */
    _sidata = LOADADDR(.data);   /* Flash LMA of .data initial values */

    .data :
    {
        . = ALIGN(4);
        _sdata = .;             /* VMA start — exported to startup.s */
        *(.data)
        *(.data*)
        . = ALIGN(4);
        _edata = .;             /* VMA end   — exported to startup.s */
    } >RAM AT>FLASH


    /* ────────────────────────────────────────────────────────
     * .bss — uninitialised (zero-initialised) globals and statics
     *
     * The C standard requires uninitialised globals to be zero.
     * There is no initial value to store in Flash; startup.s
     * simply zeroes the RAM region [_sbss, _ebss).
     *
     * NOLOAD = no data in the Flash image; the section only
     *          exists as a RAM reservation.
     * ──────────────────────────────────────────────────────── */
    .bss (NOLOAD) :
    {
        . = ALIGN(4);
        _sbss = .;              /* exported to startup.s */
        __bss_start__ = _sbss;
        *(.bss)
        *(.bss*)
        *(COMMON)               /* tentative definitions from C */
        . = ALIGN(4);
        _ebss = .;              /* exported to startup.s */
        __bss_end__ = _ebss;
    } >RAM


    /* ────────────────────────────────────────────────────────
     * User heap and stack — size guards
     *
     * These NOLOAD sections don't emit bytes; they just advance
     * the location counter so the linker can verify that the
     * combined heap + stack actually fits in the remaining RAM.
     *
     * If the combined usage exceeds RAM, you get:
     *   "region `RAM' overflowed by N bytes"
     * ──────────────────────────────────────────────────────── */
    ._user_heap_stack (NOLOAD) :
    {
        . = ALIGN(8);
        PROVIDE(end = .);        /* newlib sbrk() starts here */
        PROVIDE(_end = .);
        . = . + _Min_Heap_Size;
        . = . + _Min_Stack_Size;
        . = ALIGN(8);
    } >RAM


    /* ────────────────────────────────────────────────────────
     * _estack — initial Main Stack Pointer value
     *
     * Placed at the very top of RAM (0x20000000 + 20K = 0x20005000).
     * The vector table stores this as its very first word;
     * the Cortex-M3 hardware loads it into MSP on reset.
     * ──────────────────────────────────────────────────────── */
    _estack = ORIGIN(RAM) + LENGTH(RAM);


    /* ────────────────────────────────────────────────────────
     * Discard debugging sections not needed in the final binary
     * ──────────────────────────────────────────────────────── */
    /DISCARD/ :
    {
        libc.a(*)
        libm.a(*)
        libgcc.a(*)
    }

    .ARM.attributes 0 :
    {
        *(.ARM.attributes)
    }
}

/* end of linker_script.ld */
