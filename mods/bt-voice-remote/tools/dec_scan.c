#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <dlfcn.h>
#include <stdint.h>

/* 用原厂 adpcm_decoder1 对 0xFC 帧的 16 字节负载做偏移扫描 */
int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IONBF, 0);
    const char *in = argc > 1 ? argv[1] : "/data/local/tmp/voice3.raw";
    void *hd = dlopen("/vendor/lib/libhbgdecode.so", RTLD_NOW | RTLD_GLOBAL);
    if (!hd) { printf("dlopen fail\n"); return 1; }
    Dl_info info;
    dladdr(dlsym(hd, "hbg_init"), &info);
    typedef int (*dec_t)(unsigned char *, short *, int, int *);
    dec_t dec = (dec_t)((unsigned char *)info.dli_fbase + 0x862d);

    FILE *fi = fopen(in, "rb");
    if (!fi) { printf("open fail\n"); return 1; }
    fseek(fi, 0, SEEK_END); long n = ftell(fi); fseek(fi, 0, SEEK_SET);
    unsigned char *buf = malloc(n); fread(buf, 1, n, fi); fclose(fi);

    /* 1) 整块4字节头+16字节音频的流（偏移=0 起） */
    unsigned char *s20 = malloc(n); long n20 = 0;
    /* 2) 去掉4字节头、只留16字节音频的流 */
    unsigned char *s16 = malloc(n); long n16 = 0;
    for (long p = 0; p + 21 <= n; p += 21) {
        if (buf[p] != 0xFC) continue;
        memcpy(s20 + n20, buf + p + 1, 20); n20 += 20;
        memcpy(s16 + n16, buf + p + 5, 16); n16 += 16;
    }
    printf("v20=%ld v16=%ld\n", n20 / 20, n16 / 16);

    short out[2048];
    double best = 1e9; int bestOff = -1, bestMode = -1;
    for (int mode = 0; mode < 2; mode++) {
        unsigned char *s = mode ? s16 : s20;
        long len = mode ? n16 : n20;
        for (int off = 0; off < 20; off++) {
            int state[2] = {0, 0};
            long sum = 0, cnt = 0, clip = 0, peak = 0;
            for (long p = off; p + 20 <= len; p += 20) {
                int r = dec(s + p, out, 20, state);
                if (r < 0) break;
                for (int i = 0; i < 40; i++) {
                    int v = out[i]; if (v < 0) v = -v;
                    sum += (long)out[i] * out[i]; cnt++;
                    if (v > 32000) clip++;
                    if (v > peak) peak = v;
                }
            }
            if (!cnt) continue;
            double rms = sqrt((double)sum / cnt);
            double cr = (double)clip / cnt;
            printf("mode=%d(%s) off=%2d rms=%6.0f clip=%.3f peak=%d\n",
                   mode, mode ? "16B" : "20B", off, rms, cr, peak);
            if (cr < best) { best = cr; bestOff = off; bestMode = mode; }
        }
    }
    printf("BEST mode=%d off=%d clip=%.3f\n", bestMode, bestOff, best);

    /* 用最佳偏移导出 */
    unsigned char *s = bestMode ? s16 : s20;
    long len = bestMode ? n16 : n20;
    int state[2] = {0, 0};
    FILE *fo = fopen("/data/local/tmp/best.pcm", "wb");
    for (long p = bestOff; p + 20 <= len; p += 20) {
        int r = dec(s + p, out, 20, state);
        if (r < 0) break;
        fwrite(out, 2, 40, fo);
    }
    fclose(fo);
    return 0;
}