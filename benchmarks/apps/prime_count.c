#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>

int main(void) {
    int64_t count = 0;
    for (int64_t n = 2; n < 200001; ++n) {
        bool prime = true;
        for (int64_t d = 2; d < 448; ++d) {
            if (d < n && n % d == 0) prime = false;
        }
        if (prime && count >= 0 && count < 200000) ++count;
    }
    printf("%lld\n", (long long)count);
    return 0;
}
