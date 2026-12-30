/* SPDX-License-Identifier: GPL-2.0-or-later
 * ctrw.ko: makes the MTD partition "container" writable. RAM only, writes no flash, gone after a restart.
 * The same in C (struct mtd_info of Linux 6.12: flags at offset 4, size at offset 8):
 *
 *	static int __init ctrw_init(void)
 *	{
 *		struct mtd_info *m = get_mtd_device_nm("container");
 *		int ret = -EINVAL;
 *
 *		if (IS_ERR(m))
 *			return PTR_ERR(m);
 *		if (m->size == 0x0c800000 && m->flags == 0) {
 *			m->flags = MTD_WRITEABLE;
 *			ret = 0;
 *		}
 *		put_mtd_device(m);
 *		return ret;
 *	}
 *
 * ko_yap.py wraps the machine code of this file into a module for exactly one firmware build.
 */
	.section .init.text, "ax", @progbits
	.globl	init_module
	.type	init_module, %function
init_module:
	stp	x29, x30, [sp, #-32]!
	mov	x29, sp
	str	x19, [sp, #16]
	adrp	x0, .Lname
	add	x0, x0, :lo12:.Lname
	bl	get_mtd_device_nm
	cmn	x0, #1, lsl #12
	b.hi	2f
	mov	x19, x0
	mov	w0, #-22
	ldr	x1, [x19, #8]
	mov	x2, #0xc800000
	cmp	x1, x2
	b.ne	1f
	ldr	w1, [x19, #4]
	cbnz	w1, 1f
	mov	w1, #0x400
	str	w1, [x19, #4]
	mov	w0, #0
1:	str	w0, [sp, #24]
	mov	x0, x19
	bl	put_mtd_device
	ldr	w0, [sp, #24]
2:	ldr	x19, [sp, #16]
	ldp	x29, x30, [sp], #32
	ret
	.size	init_module, .-init_module
	.section .rodata.str1.8, "aMS", @progbits, 1
.Lname:	.asciz	"container"
