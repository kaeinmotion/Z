#include <stdio.h>

int main(void) {
    int a[1000];
    for (int i = 0; i < 1000; ++i)
        a[i] = (i * i + 3 * i + 7) % 97;
    int best = 1, start = 0, current = 1;
    for (int i = 1; i < 1000; ++i) {
        current = a[i] > a[i - 1] ? current + 1 : 1;
        if (current > best) {
            best = current;
            start = i - current + 1;
        }
    }
    printf("%d\n%d\n", best, start);
    return 0;
}
