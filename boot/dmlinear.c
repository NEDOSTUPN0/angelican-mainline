// SPDX-License-Identifier: GPL-2.0
/*
 * dmlinear <name> <device> <start> <sectors>
 *
 * Map a part of a block device with device-mapper's linear target, like
 *   dmsetup create <name> --table "0 <sectors> linear <device> <start>"
 * and print the minor number, so /dev/dm-<minor> is the new device. Static and
 * without a libc (tools/include/nolibc), since the initramfs has no dmsetup.
 */
#include <linux/dm-ioctl.h>

static union {
	struct dm_ioctl io;
	char raw[4096];
} u;

static int dm(int fd, unsigned long cmd, const char *name)
{
	u.io.version[0] = DM_VERSION_MAJOR;
	u.io.data_size = sizeof(u);
	u.io.data_start = sizeof(u.io);
	strlcpy(u.io.name, name, sizeof(u.io.name));
	return ioctl(fd, cmd, &u);
}

int main(int argc, char **argv)
{
	struct dm_target_spec *t = (void *)(u.raw + sizeof(u.io));
	int fd, minor;

	if (argc != 5) {
		fprintf(stderr, "usage: dmlinear <name> <device> <start> <sectors>\n");
		return 2;
	}
	fd = open("/dev/mapper/control", O_RDWR);
	if (fd < 0) {
		perror("/dev/mapper/control");
		return 1;
	}
	if (dm(fd, DM_DEV_CREATE, argv[1])) {
		perror("create");
		return 1;
	}
	minor = u.io.dev & 0xff;	/* below 256 maps here */

	memset(&u, 0, sizeof(u));
	t->length = strtoull(argv[4], NULL, 10);
	strlcpy(t->target_type, "linear", sizeof(t->target_type));
	snprintf((char *)(t + 1), 512, "%s %s", argv[2], argv[3]);
	u.io.target_count = 1;
	if (dm(fd, DM_TABLE_LOAD, argv[1])) {
		perror("table");
		goto remove;
	}
	memset(&u, 0, sizeof(u));	/* no DM_SUSPEND_FLAG: resume */
	if (dm(fd, DM_DEV_SUSPEND, argv[1])) {
		perror("resume");
		goto remove;
	}
	printf("%d\n", minor);
	return 0;

remove:
	memset(&u, 0, sizeof(u));
	dm(fd, DM_DEV_REMOVE, argv[1]);
	return 1;
}
