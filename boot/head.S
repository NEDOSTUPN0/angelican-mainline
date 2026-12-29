/* SPDX-License-Identifier: GPL-2.0-only */
/* arm64 Image header and entry, see shim.c. LK enters here with x0 = its FDT. */
	.text				/* head.o is linked first */
	.global _start
_start:
	b	1f
	.long	0
	.quad	0x80000			/* text_offset */
	.quad	IMAGE_SIZE		/* image_size */
	.quad	0xa			/* flags: LE, 4K pages, anywhere */
	.quad	0, 0, 0
	.ascii	"ARM\x64"
	.long	0
1:	ldr	x1, =STACK_TOP
	mov	sp, x1
	ldr	x1, =DTB_ADDR
	bl	shim_main
	ldr	x0, =DTB_ADDR
	mov	x1, xzr
	mov	x2, xzr
	mov	x3, xzr
	ldr	x4, =KERNEL_ADDR
	br	x4
	.ltorg
