#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int64_t z_lex_bytes(const int64_t *, int64_t, int64_t, int64_t *, int64_t);
bool z_parse_return_literal_from(const int64_t *, int64_t, const int64_t *, int64_t,
                                 int64_t, int64_t, int64_t *, int64_t);
bool z_ref_return_literal_from(const int64_t *, int64_t, const int64_t *, int64_t,
                               int64_t, int64_t, int64_t *, int64_t);
bool z_parse_return_literal(const int64_t *, int64_t, const int64_t *, int64_t,
                            int64_t, int64_t *, int64_t);
bool z_ref_return_literal(const int64_t *, int64_t, const int64_t *, int64_t,
                          int64_t, int64_t *, int64_t);

static uint32_t next_random(uint32_t *state) {
    *state = *state * UINT32_C(1664525) + UINT32_C(1013904223);
    return *state;
}

int main(void) {
    static const char *const fragments[] = {
        "return x", "return -1", "return f(a,b)", "return x + 2",
        "return", "return x(", "abc", "# return 1", "return x y", ""
    };
    uint32_t random = 278;
    for (unsigned test = 0; test < 12000; ++test) {
        char text[256] = {0};
        size_t length = 0;
        for (unsigned i = 0; i < 4; ++i) {
            const char *part = fragments[next_random(&random) %
                (sizeof fragments / sizeof fragments[0])];
            size_t n = strlen(part);
            if (length + n + 1 >= sizeof text) return 2;
            memcpy(text + length, part, n);
            length += n;
            text[length++] = '\n';
        }
        int64_t source[256] = {0}, tokens[256] = {0};
        for (size_t i = 0; i < length; ++i) source[i] = (unsigned char)text[i];
        z_lex_bytes(source, 256, (int64_t)length, tokens, 256);
        int64_t from = next_random(&random) % (length + 1);
        int64_t a[2] = {0}, b[2] = {0};
        bool x = z_ref_return_literal_from(source, 256, tokens, 256, (int64_t)length, from, a, 2);
        bool y = z_parse_return_literal_from(source, 256, tokens, 256, (int64_t)length, from, b, 2);
        if (x != y || memcmp(a, b, sizeof a)) return 1;
        x = z_ref_return_literal(source, 256, tokens, 256, (int64_t)length, a, 2);
        y = z_parse_return_literal(source, 256, tokens, 256, (int64_t)length, b, 2);
        if (x != y || memcmp(a, b, sizeof a)) return 1;
    }
    puts("12000 typed return wrapper differential cases passed");
    return 0;
}
