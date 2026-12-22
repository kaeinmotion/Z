#include <stdio.h>

int main(void) {
    int counts[251] = {0};
    for (int i = 0; i < 4096; ++i) {
        int value = (3 * i * i + 17 * i + 11) % 251;
        ++counts[value];
    }
    int best = 0;
    for (int i = 1; i < 251; ++i) {
        if (counts[i] > counts[best]) best = i;
    }
    printf("%d\n%d\n", best, counts[best]);
    return 0;
}
