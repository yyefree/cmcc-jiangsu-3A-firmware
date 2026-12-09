#include <stdio.h>
#include <stdlib.h>
#include <fcntl.h>
#include <unistd.h>
#include <string.h>
#include <time.h>

/* 精确记录每次 read() 的长度与内容，避免错位解析
   输出格式: 每帧 1 字节长度 + data
   用法: hidrec /dev/hidraw0 out.raw 秒数 */
int main(int argc, char **argv) {
    const char *dev = argc > 1 ? argv[1] : "/dev/hidraw0";
    const char *out = argc > 2 ? argv[2] : "/data/local/tmp/hrec.raw";
    int secs = argc > 3 ? atoi(argv[3]) : 60;

    int fd = open(dev, O_RDONLY | O_NONBLOCK);
    if (fd < 0) { perror("open"); return 1; }
    FILE *f = fopen(out, "wb");
    if (!f) { perror("fopen"); return 1; }

    unsigned char buf[128];
    long frames = 0, bytes = 0;
    time_t t0 = time(NULL);
    while (time(NULL) - t0 < secs) {
        ssize_t n = read(fd, buf, sizeof(buf));
        if (n > 0) {
            unsigned char len = (unsigned char)n;
            fwrite(&len, 1, 1, f);
            fwrite(buf, 1, (size_t)n, f);
            frames++; bytes += n;
        } else {
            usleep(3000);
        }
        if (frames % 200 == 0) fflush(f);
    }
    fflush(f); fclose(f); close(fd);
    printf("frames=%ld bytes=%ld -> %s\n", frames, bytes, out);
    return 0;
}