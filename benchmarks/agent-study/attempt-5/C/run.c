#include <stdio.h>

int main(void) {
    int previous = (0 * 0 + 3 * 0 + 7) % 97;
    int run_length = 1, run_start = 0;
    int best_length = 1, best_start = 0;

    for (int i = 1; i < 1000; ++i) {
        int value = (i * i + 3 * i + 7) % 97;
        if (value > previous) {
            ++run_length;
        } else {
            run_length = 1;
            run_start = i;
        }
        if (run_length > best_length) {
            best_length = run_length;
            best_start = run_start;
        }
        previous = value;
    }

    printf("%d\n%d\n", best_length, best_start);
    return 0;
}
