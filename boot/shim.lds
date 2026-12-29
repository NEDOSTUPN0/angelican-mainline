/* SPDX-License-Identifier: GPL-2.0-only */
SECTIONS
{
	. = BASE;
	.text : { *(.text .text.*) *(.rodata .rodata.*) *(.data .data.*) *(.bss .bss.*) }
	/DISCARD/ : { *(.eh_frame*) *(.comment) *(.note*) }
}
