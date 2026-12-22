#include <stdio.h>

int main(void) {
    int a[1000];
    for (int i = 0; i < 1000; ++i)
        a[i] = (i*i + 3*i + 7) % 97;
    int best = 1, start = 0, length = 1, current = 0;
    for (int i = 1; i < 1000; ++i) {
        if (a[i] > a[i-1]) ++length;
        else { length = 1; current = i; }
        if (length > best) { best = length; start = current; }
    }
    printf("%d\n%d\n", best, start);
    return 0;
}
