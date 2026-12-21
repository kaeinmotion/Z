#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int64_t *bins = calloc(256, sizeof(*bins));
    if (!bins) return 1;
    for (int64_t i = 0; i < 2000000; ++i) {
        int64_t pixel = (i * 73 + 19) % 256;
        if (pixel >= 0 && pixel < 256) {
            int64_t value = bins[pixel];
            if (value >= 0 && value < 2000000) bins[pixel] = value + 1;
        }
    }
    int64_t total = 0;
    for (int64_t j = 0; j < 256; ++j) {
        int64_t value = bins[j];
        printf("%lld\n", (long long)value);
        if (value >= 0 && value <= 2000000 && total >= 0 && total < 100000000)
            total += value;
    }
    printf("%lld\n", (long long)total);
    free(bins);
    return 0;
}
