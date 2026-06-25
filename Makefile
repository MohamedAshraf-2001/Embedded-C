# ═══════════════════════════════════════════════════════════════════════════
#  Makefile — STM32F103C8 bare-metal LED blink
#  Toolchain: arm-none-eabi-gcc (GNU Arm Embedded Toolchain)
# ═══════════════════════════════════════════════════════════════════════════

# ── Toolchain prefix ────────────────────────────────────────────────────────
# All binaries share the prefix "arm-none-eabi-":
#   arm       = target ISA
#   none      = no OS (bare-metal)
#   eabi      = Embedded Application Binary Interface (calling convention)
PREFIX  = arm-none-eabi-
CC      = $(PREFIX)gcc          # C compiler
AS      = $(PREFIX)gcc          # We assemble .s with GCC (it calls as internally)
LD      = $(PREFIX)gcc          # We link with GCC (it calls ld internally)
OBJCOPY = $(PREFIX)objcopy      # Convert ELF → binary / Intel HEX
OBJDUMP = $(PREFIX)objdump      # Disassemble / inspect ELF
SIZE    = $(PREFIX)size         # Print section sizes

# ── Project layout ──────────────────────────────────────────────────────────
TARGET  = stm32_blink
SRCDIR  = src
BUILDDIR= build
LDSCRIPT= linker_script.ld

SRCS    = $(SRCDIR)/startup.s \
          $(SRCDIR)/main.c

OBJS    = $(BUILDDIR)/startup.o \
          $(BUILDDIR)/main.o

# ── CPU / Architecture flags ─────────────────────────────────────────────────
# -mcpu=cortex-m3      : generate code for the Cortex-M3 core
# -mthumb              : use Thumb-2 16/32-bit instruction set (NOT 32-bit ARM)
# -mfloat-abi=soft     : software floating-point (no FPU on Cortex-M3)
CPU_FLAGS = -mcpu=cortex-m3 -mthumb -mfloat-abi=soft

# ── C compiler flags ─────────────────────────────────────────────────────────
# -O2                  : optimise for speed (use -Og for debug)
# -Wall -Wextra        : enable almost all warnings
# -ffunction-sections  : put each function in its own .text.funcname section
# -fdata-sections      : put each variable in its own .data.varname section
#   └─ These two allow the linker to discard unused functions/data (GC)
# -ffreestanding       : no hosted C runtime assumed (no main() signature check)
# -nostdlib            : don't link standard C libraries automatically
CFLAGS  = $(CPU_FLAGS) \
           -O2 \
           -Wall -Wextra \
           -ffunction-sections \
           -fdata-sections \
           -ffreestanding \
           -nostdlib \
           -std=c99

# ── Assembler flags ──────────────────────────────────────────────────────────
# Same CPU flags apply; GCC passes them to the assembler transparently
ASFLAGS = $(CPU_FLAGS)

# ── Linker flags ─────────────────────────────────────────────────────────────
# -T $(LDSCRIPT)       : use our linker script
# -Wl,--gc-sections    : garbage-collect unused input sections
#                        (works with -ffunction-sections / -fdata-sections)
# -Wl,-Map=...         : generate a map file showing every symbol's address
# -nostartfiles        : don't link crt0.o (we supply our own startup.s)
# -nostdlib            : don't link standard libraries
# -lc -lgcc            : link minimal libc (printf etc.) and libgcc (soft division)
#   Note: if you don't use printf/malloc you can drop -lc
LDFLAGS = $(CPU_FLAGS) \
           -T $(LDSCRIPT) \
           -Wl,--gc-sections \
           -Wl,-Map=$(BUILDDIR)/$(TARGET).map \
           -nostartfiles \
           -nostdlib \
           -lc -lgcc

# ═══════════════════════════════════════════════════════════════════════════
# RULES
# ═══════════════════════════════════════════════════════════════════════════

.PHONY: all clean flash dump size

# Default target: build the ELF then convert to .bin and .hex
all: $(BUILDDIR)/$(TARGET).elf $(BUILDDIR)/$(TARGET).bin $(BUILDDIR)/$(TARGET).hex
	@echo ""
	@$(MAKE) size

# ── Create build directory ───────────────────────────────────────────────────
$(BUILDDIR):
	mkdir -p $(BUILDDIR)

# ── Compile C sources ────────────────────────────────────────────────────────
# $< = first prerequisite (the .c file)
# $@ = target (the .o file)
$(BUILDDIR)/main.o: $(SRCDIR)/main.c | $(BUILDDIR)
	$(CC) $(CFLAGS) -c $< -o $@

# ── Assemble startup file ────────────────────────────────────────────────────
# GCC can assemble .s files directly; the -x assembler-with-cpp flag is added
# automatically when the file extension is .s (lowercase).
$(BUILDDIR)/startup.o: $(SRCDIR)/startup.s | $(BUILDDIR)
	$(AS) $(ASFLAGS) -c $< -o $@

# ── Link ─────────────────────────────────────────────────────────────────────
# Produces an ELF file containing debug info, section headers, symbols etc.
$(BUILDDIR)/$(TARGET).elf: $(OBJS) $(LDSCRIPT)
	$(LD) $(OBJS) $(LDFLAGS) -o $@

# ── Convert ELF → raw binary ─────────────────────────────────────────────────
# objcopy strips the ELF wrapper and writes pure bytes starting from the
# lowest LMA.  This is what you flash to address 0x08000000.
$(BUILDDIR)/$(TARGET).bin: $(BUILDDIR)/$(TARGET).elf
	$(OBJCOPY) -O binary $< $@

# ── Convert ELF → Intel HEX ──────────────────────────────────────────────────
# Intel HEX is a text format that embeds absolute addresses.  Some flashers
# (ST-LINK Utility, openocd) prefer it over raw binary.
$(BUILDDIR)/$(TARGET).hex: $(BUILDDIR)/$(TARGET).elf
	$(OBJCOPY) -O ihex $< $@

# ── Print section sizes ───────────────────────────────────────────────────────
size: $(BUILDDIR)/$(TARGET).elf
	@echo "=== Section sizes ==="
	$(SIZE) --format=SysV $<

# ── Disassemble (for learning / debugging) ────────────────────────────────────
dump: $(BUILDDIR)/$(TARGET).elf
	$(OBJDUMP) -d -S $< | less

# ── Flash via ST-Link + OpenOCD ───────────────────────────────────────────────
# Requires: openocd installed, ST-Link V2 connected
flash: $(BUILDDIR)/$(TARGET).bin
	openocd \
	  -f interface/stlink-v2.cfg \
	  -f target/stm32f1x.cfg \
	  -c "program $(BUILDDIR)/$(TARGET).bin verify reset exit 0x08000000"

# ── Flash via STM32_Programmer_CLI (ST official tool) ─────────────────────────
flash-stm32prog: $(BUILDDIR)/$(TARGET).hex
	STM32_Programmer_CLI \
	  -c port=SWD freq=4000 reset=HWrst \
	  -d $< \
	  -v -hardRst

# ── Clean build artifacts ─────────────────────────────────────────────────────
clean:
	rm -rf $(BUILDDIR)
