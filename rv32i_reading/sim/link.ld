OUTPUT_ARCH("riscv")
ENTRY(_start)

SECTIONS
{
  . = 0x80000000;
  .text : { *(.text.init) *(.text .text.*) }

  . = ALIGN(0x100);
  .tohost : { *(.tohost) }

  .data : { *(.data .data.*) }
  .bss (NOLOAD) : { *(.bss .bss.*) }
}
