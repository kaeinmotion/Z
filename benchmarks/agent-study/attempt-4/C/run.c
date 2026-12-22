#include <stdio.h>

int main(void) {
    int values[1000];
    for (int i = 0; i < 1000; ++i) {
        values[i] = (i * i + 3 * i + 7) % 97;
    }

    int best_length = 1, best_start = 0;
    int start = 0;
    for (int i = 1; i < 1000; ++i) {
        if (values[i] <= values[i - 1]) {
            start = i;
        }
        int length = i - start + 1;
        if (length > best_length) {
            best_length = length;
            best_start = start;
        }
    }
    printf("%d\n%d\n", best_length, best_start);
    return 0;
}
