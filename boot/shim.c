// SPDX-License-Identifier: GPL-2.0-only
/*
 * Boot shim for the MT6765 LK bootloader.
 *
 * LK passes its own downstream FDT, which a mainline kernel cannot use. The
 * embedded DTB replaces it, except for data only LK knows: the eFuse words in
 * /chosen/atag,devinfo (thermal calibration), copied over a placeholder of the
 * same size. If anything looks odd the placeholder is left alone.
 *
 * Runs with the MMU off: build with -mstrict-align -mgeneral-regs-only.
 */
typedef unsigned int u32;
typedef unsigned char u8;

#define FDT_MAGIC	0xd00dfeed
#define FDT_BEGIN_NODE	1
#define FDT_END_NODE	2
#define FDT_PROP	3
#define FDT_NOP		4

static u32 be(const u32 *p)
{
	return __builtin_bswap32(*(const volatile u32 *)p);
}

static int same(const char *a, const char *b)
{
	while (*a && *a == *b)
		a++, b++;
	return *a == *b;
}

/* Property of the /chosen node, which is a direct child of the root. */
static u8 *chosen_prop(u32 *fdt, const char *name, u32 *len)
{
	const char *strings;
	int depth = 0, in_chosen = 0;
	u32 *p, *end;

	if (((unsigned long)fdt & 7) || be(fdt) != FDT_MAGIC)
		return 0;
	strings = (const char *)fdt + be(fdt + 3);
	p = fdt + be(fdt + 2) / 4;
	end = p + be(fdt + 9) / 4;

	while (p < end) {
		switch (be(p++)) {
		case FDT_BEGIN_NODE: {
			const char *n = (const char *)p;
			u32 l = 0;

			if (++depth == 2)
				in_chosen = same(n, "chosen");
			while (n[l])
				l++;
			p += l / 4 + 1;
			break;
		}
		case FDT_END_NODE:
			if (depth-- == 2)
				in_chosen = 0;
			break;
		case FDT_PROP: {
			u32 l = be(p);

			if (in_chosen && depth == 2 && same(strings + be(p + 1), name)) {
				*len = l;
				return (u8 *)(p + 2);
			}
			p += 2 + (l + 3) / 4;
			break;
		}
		case FDT_NOP:
			break;
		default:
			return 0;
		}
	}
	return 0;
}

void shim_main(u32 *lk, u32 *dtb)
{
	u32 slen, dlen, i;
	volatile u8 *dst = chosen_prop(dtb, "atag,devinfo", &dlen);
	const volatile u8 *src;

	if (!lk || !dst)
		return;
	src = chosen_prop(lk, "atag,devinfo", &slen);
	if (!src || slen != dlen)
		return;
	for (i = 0; i < slen; i++)
		dst[i] = src[i];
}
