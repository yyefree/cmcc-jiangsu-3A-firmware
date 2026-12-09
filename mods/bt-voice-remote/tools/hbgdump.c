#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <dlfcn.h>
#include <unistd.h>
#include <stdint.h>

int main(int argc, char **argv) {
    setvbuf(stdout, NULL, _IONBF, 0);
    const char *out = argc > 1 ? argv[1] : "/data/local/tmp/pcm.raw";
    void *hd = dlopen("/vendor/lib/libhbgdecode.so", RTLD_NOW | RTLD_GLOBAL);
    printf("dlopen decode=%p %s\n", hd, hd ? "" : dlerror());
    if (!hd) return 1;
    void *hb = dlopen("/vendor/lib/libhbg.so", RTLD_NOW);
    printf("dlopen hbg=%p %s\n", hb, hb ? "" : dlerror());
    if (!hb) return 1;

    int (*hbg_init)(void) = dlsym(hd, "hbg_init");
    int (*check_hidraw)(void) = dlsym(hd, "check_hidraw");
    int (*is_hidraw_valid)(const char *) = dlsym(hd, "is_hidraw_valid");
    int (*reg_cb)(void) = dlsym(hb, "registerAudioDataCB");
    int (*start)(void) = dlsym(hb, "startReceiveAudioData");
    int (*stop)(void) = dlsym(hb, "stopReceiveAudioData");
    int (*rd)(void *, void *, int) = dlsym(hb, "in_hbg_read");
    int (*rate)(void) = dlsym(hb, "in_hbg_get_sample_rate");
    int (*ch)(void) = dlsym(hb, "in_hbg_get_channels");
    int (*fmt)(void) = dlsym(hb, "in_hbg_get_format");
    int (*hid)(void) = dlsym(hb, "is_hbg_hidraw");
    printf("syms init=%p check=%p valid=%p reg=%p start=%p read=%p\n",
           hbg_init, check_hidraw, is_hidraw_valid, reg_cb, start, rd);

    printf("init=%d\n", hbg_init ? hbg_init() : -99);
    sleep(1);
    printf("check_hidraw=%d\n", check_hidraw ? check_hidraw() : -99);
    printf("valid(hidraw0)=%d\n", is_hidraw_valid ? is_hidraw_valid("hidraw0") : -99);
    printf("is_hbg_hidraw=%d\n", hid ? hid() : -99);
    printf("after init: check=%d hid=%d rate=%d ch=%d fmt=%d\n",
           check_hidraw ? check_hidraw() : -99, hid ? hid() : -99,
           rate ? rate() : -99, ch ? ch() : -99, fmt ? fmt() : -99);
    printf("valid2=%d\n", is_hidraw_valid ? is_hidraw_valid("hidraw0") : -99);
    printf("reg=%d\n", reg_cb ? reg_cb() : -99);
    printf("start=%d\n", start ? start() : -99);
    usleep(300 * 1000);
    printf("after start: hid=%d\n", hid ? hid() : -99);

    FILE *f = fopen(out, "wb");
    unsigned char ctx[0x100];
    memset(ctx, 0, sizeof(ctx));
    short buf[1024];
    long total = 0;
    for (int i = 0; i < 4000; i++) {
        int n = rd(ctx, buf, sizeof(buf));
        if (n > 0) {
            fwrite(buf, 1, n, f);
            total += n;
        } else {
            usleep(20 * 1000);
        }
        if (i % 200 == 0) {
            fflush(f);
            printf("t=%d bytes=%ld\n", i, total);
        }
    }
    fclose(f);
    printf("done bytes=%ld -> %s\n", total, out);
    if (stop) stop();
    return 0;
}

