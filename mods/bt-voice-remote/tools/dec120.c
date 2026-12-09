#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <dlfcn.h>
#include <stdint.h>

/* 用法: dec120 <raw含FC帧> <输出pcm> */
int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IONBF, 0);
    if (argc < 3) { printf("usage: dec120 in.raw out.pcm\n"); return 1; }
    void *hd = dlopen("/vendor/lib/libhbgdecode.so", RTLD_NOW | RTLD_GLOBAL);
    if (!hd) { printf("dlopen fail %s\n", dlerror()); return 1; }
    void *init = dlsym(hd, "hbg_init");
    Dl_info info;
    if (!dladdr(init, &info)) { printf("dladdr fail\n"); return 1; }
    unsigned char *base = (unsigned char *)info.dli_fbase;
    printf("base=%p hbg_init=%p\n", base, init);

    typedef int (*dec_t)(unsigned char *, short *, int, int *);
    dec_t dec = (dec_t)(base + 0x862d);
    printf("adpcm_decoder1=%p\n", dec);

    FILE *fi = fopen(argv[1], "rb");
    if (!fi) { printf("open in fail\n"); return 1; }
    fseek(fi, 0, SEEK_END); long n = ftell(fi); fseek(fi, 0, SEEK_SET);
    unsigned char *buf = malloc(n); fread(buf, 1, n, fi); fclose(fi);
    printf("input %ld bytes\n", n);

    FILE *fo = fopen(argv[2], "wb");
    int state[2] = {0, 0};
    unsigned char blk[20];
    short out[512];
    long frames = 0, samples = 0;
    for (long p = 0; p + 21 <= n; p += 21) {
        if (buf[p] != 0xFC) continue;
        memcpy(blk, buf + p + 1, 20);
        memset(out, 0, sizeof(out));
        int r = dec(blk, out, 20, state);
        if (r < 0) { printf("dec err %d at frame %ld\n", r, frames); break; }
        fwrite(out, 2, 40, fo);
        samples += 40; frames++;
    }
    fclose(fo);
    printf("frames=%ld samples=%ld (%.1f Hz if 1s) state=%d,%d\n",
           frames, samples, (double)samples, state[0], state[1]);
    return 0;
}
