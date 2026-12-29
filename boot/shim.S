/* SPDX-License-Identifier: GPL-2.0 */
/*
 * Minimal boot shim for MT6765 LK: LK hands over its own downstream FDT, which
 * a mainline kernel cannot use. Drop it and enter the embedded kernel in place
 * with the embedded DTB. Caches/MMU state is what LK leaves for any arm64 Image.
 */
	.text
	.global _start
_start:
	b	1f			/* arm64 Image header */
	.long	0
	.quad	0x80000			/* text_offset */
	.quad	IMAGE_SIZE		/* image_size */
	.quad	0xa			/* flags: LE, 4K pages, anywhere */
	.quad	0, 0, 0
	.ascii	"ARM\x64"
	.long	0
1:	ldr	x0, =DTB_ADDR
	mov	x1, xzr
	mov	x2, xzr
	mov	x3, xzr
	ldr	x4, =KERNEL_ADDR
	br	x4
	.ltorg
