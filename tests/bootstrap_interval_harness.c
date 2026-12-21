#define main bootstrap_interval_main
#include "bootstrap_interval.c"
#undef main
#include <assert.h>

int main(void) {
    int64_t bounds[2];
    const int operations[] = {'+', '-', '*', '/', '%'};
    for (int a = -8; a <= 8; ++a) {
        for (int b = a; b <= 8; ++b) {
            for (int c = -8; c <= 8; ++c) {
                for (int d = c; d <= 8; ++d) {
                    for (size_t k = 0; k < sizeof(operations) / sizeof(*operations); ++k) {
                        int op = operations[k];
                        bool proven = z_interval_binary(op, a, b, c, d, bounds, 2);
                        if ((op == '/' || op == '%') && c <= 0 && d >= 0) {
                            assert(!proven);
                            continue;
                        }
                        assert(proven);
                        for (int x = a; x <= b; ++x) {
                            for (int y = c; y <= d; ++y) {
                                int value = 0;
                                switch (op) {
                                    case '+': value = x + y; break;
                                    case '-': value = x - y; break;
                                    case '*': value = x * y; break;
                                    case '/': value = x / y; break;
                                    case '%': value = x % y; break;
                                }
                                assert(bounds[0] <= value && value <= bounds[1]);
                            }
                        }
                    }
                }
            }
        }
    }
    return 0;
}
