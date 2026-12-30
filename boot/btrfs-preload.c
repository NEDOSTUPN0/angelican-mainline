// SPDX-License-Identifier: GPL-2.0
/*
 * btrfs-preload <directory> <tree>...
 *
 * Read whole btrfs trees into the page cache, so that later reads do not have to
 * fetch checksums and file extents from the eMMC one small block at a time.
 * Tree 7 holds the checksums, 0 is the subvolume of <directory>.
 */
#include <linux/btrfs.h>

#define SIZE (1 << 20)

static union {
	struct btrfs_ioctl_search_args_v2 a;
	char raw[sizeof(struct btrfs_ioctl_search_args_v2) + SIZE];
} u;

static int preload(int fd, unsigned long long tree)
{
	struct btrfs_ioctl_search_key *k = &u.a.key;
	struct btrfs_ioctl_search_header h;
	unsigned long long obj = 0, off = 0;
	unsigned int type = 0, i;
	char *p;

	for (;;) {
		memset(&u.a, 0, sizeof(u.a));
		k->tree_id = tree;
		k->min_objectid = obj;
		k->min_type = type;
		k->min_offset = off;
		k->max_objectid = k->max_offset = k->max_transid = -1ULL;
		k->max_type = 255;
		k->nr_items = 1 << 30;
		u.a.buf_size = SIZE;
		if (ioctl(fd, BTRFS_IOC_TREE_SEARCH_V2, &u))
			return -1;
		if (!k->nr_items)
			return 0;
		p = (char *)u.a.buf;
		for (i = 0; i < k->nr_items; i++) {
			memcpy(&h, p, sizeof(h));
			p += sizeof(h) + h.len;
		}
		/* Go on with the next possible key */
		obj = h.objectid;
		type = h.type;
		off = h.offset + 1;
		if (!off && ++type > 255) {
			type = 0;
			obj++;
		}
	}
}

int main(int argc, char **argv)
{
	int fd, i;

	if (argc < 3) {
		fprintf(stderr, "usage: btrfs-preload <directory> <tree>...\n");
		return 2;
	}
	fd = open(argv[1], O_RDONLY);
	if (fd < 0) {
		perror(argv[1]);
		return 1;
	}
	for (i = 2; i < argc; i++)
		if (preload(fd, strtoull(argv[i], NULL, 10))) {
			perror("btrfs-preload");
			return 1;
		}
	return 0;
}
