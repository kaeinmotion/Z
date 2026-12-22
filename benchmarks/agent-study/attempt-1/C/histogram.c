#include <stdio.h>
int main(void) {
    int bins[256] = {0};
    int total = 0;
    for (int i = 0; i < 2000000; ++i) {
        ++bins[(i * 73 + 19) % 256];
        ++total;
    }
    for (int b = 0; b < 256; ++b) printf("%d\n", bins[b]);
    printf("%d\n", total);
    return 0;
}
