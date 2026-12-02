/* Minimal raw I2C writer.
 *
 * The Surface Book 1's ACPI SAM device (MSHW0030, address 0x28) is already
 * claimed by hid-sensor-hub, so the normal i2c-dev guard refuses the address
 * with EBUSY. I2C_SLAVE_FORCE bypasses that guard, which is what we need to
 * send the firmware's 27-byte SAM command ourselves.
 *
 * usage: i2craw BUS ADDR BYTE [BYTE ...]   (bytes accept 0x.. and decimal)
 */
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>
#include <linux/i2c-dev.h>

int main(int argc, char **argv)
{
    if (argc < 4) {
        fprintf(stderr, "usage: %s BUS ADDR BYTE [BYTE ...]\n", argv[0]);
        return 2;
    }
    int bus = atoi(argv[1]);
    int addr = (int)strtol(argv[2], NULL, 0);

    unsigned char buf[256];
    int n = 0;
    for (int i = 3; i < argc && n < (int)sizeof(buf); i++)
        buf[n++] = (unsigned char)strtol(argv[i], NULL, 0);

    char path[32];
    snprintf(path, sizeof(path), "/dev/i2c-%d", bus);

    int fd = open(path, O_RDWR);
    if (fd < 0) { perror("open"); return 1; }

    if (ioctl(fd, I2C_SLAVE_FORCE, addr) < 0) { perror("I2C_SLAVE_FORCE"); close(fd); return 1; }

    int r = write(fd, buf, n);
    if (r < 0) { perror("write"); close(fd); return 1; }
    if (r != n) { fprintf(stderr, "short write: %d/%d\n", r, n); close(fd); return 1; }

    printf("wrote %d bytes to %s@0x%02x\n", r, path, addr);
    close(fd);
    return 0;
}
