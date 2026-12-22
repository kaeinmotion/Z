#include <stdio.h>
#include <stdbool.h>
static bool composite[200001];
int main(void) {
    int count = 0;
    for (int n = 2; n <= 200000; ++n) {
        if (!composite[n]) {
            ++count;
            if (n <= 200000 / n)
                for (int k = n * n; k <= 200000; k += n)
                    composite[k] = true;
        }
    }
    printf("%d\n", count);
    return 0;
}
