#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>

int main(void) {
    int64_t *dist = calloc(512, sizeof(*dist));
    if (!dist) return 1;
    int64_t answer = 0;
    for (int64_t repeat = 0; repeat < 32; ++repeat) {
        for (int64_t row = 0; row < 512; ++row) {
            int64_t left = 0;
            for (int64_t col = 0; col < 512; ++col) {
                int64_t cost = (row * 17 + col * 31 + repeat) % 97 + 1;
                int64_t above = dist[col];
                int64_t best = above;
                if (row == 0) best = left;
                else if (col > 0 && left < best) best = left;
                if (best >= 0 && best <= 1000000) {
                    left = best + cost;
                    dist[col] = left;
                }
            }
        }
        answer = dist[511];
    }
    printf("%lld\n", (long long)answer);
    free(dist);
    return 0;
}
