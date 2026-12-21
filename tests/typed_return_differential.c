#include <stdbool.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>

int64_t z_lex_bytes(const int64_t *, int64_t, int64_t, int64_t *, int64_t);
bool z_parse_return_literal_between(const int64_t *, int64_t, const int64_t *,
                                    int64_t, int64_t, int64_t, int64_t,
                                    int64_t *, int64_t);
bool z_typed_return_candidate(const int64_t *, int64_t, const int64_t *,
                              int64_t, int64_t, int64_t, int64_t,
                              int64_t *, int64_t);

static uint32_t next_random(uint32_t *state) {
    *state = *state * UINT32_C(1664525) + UINT32_C(1013904223);
    return *state;
}

int main(void) {
    static const char *const fragments[] = {
        "return", "return x", "return -1", "return 7", "return foo()",
        "return f(a, b)", "return x + 2", "return x * y", "returx",
        "abc", "return x(", ")", "return - 3", "return 12 / 2",
        "return x # hi", "return x +", "return x y", "return f(x,y,z)",
        "\n", " ", "# return 1", "return x)"
    };
    uint32_t random = 42;
    for (unsigned test = 0; test < 12000; ++test) {
        char text[512] = {0};
        size_t length = 0;
        unsigned pieces = 1 + next_random(&random) % 6;
        for (unsigned i = 0; i < pieces; ++i) {
            const char *part = fragments[next_random(&random) %
                                         (sizeof fragments / sizeof fragments[0])];
            size_t part_length = strlen(part);
            if (length + part_length + 2 >= sizeof text) return 2;
            if (i) text[length++] = '\n';
            memcpy(text + length, part, part_length);
            length += part_length;
        }
        if (test % 2) text[length++] = '\n';
        int64_t source[512] = {0}, tokens[512] = {0};
        for (size_t i = 0; i < length; ++i) source[i] = (unsigned char)text[i];
        z_lex_bytes(source, 512, (int64_t)length, tokens, 512);
        int64_t from = 0, until = (int64_t)length;
        if (test % 3 == 0) from = next_random(&random) % (length + 1);
        if (test % 5 == 0) until = from + next_random(&random) % (length - (size_t)from + 1);
        int64_t reference[2] = {0}, candidate[2] = {0};
        bool a = z_parse_return_literal_between(source, 512, tokens, 512,
                                                (int64_t)length, from, until, reference, 2);
        bool b = z_typed_return_candidate(source, 512, tokens, 512,
                                          (int64_t)length, from, until, candidate, 2);
        if (a != b || reference[0] != candidate[0] || reference[1] != candidate[1]) {
            fprintf(stderr, "Mismatch at case %u, range %lld..%lld: %s\n",
                    test, (long long)from, (long long)until, text);
            return 1;
        }
    }
    puts("12000 typed return differential cases passed");
    return 0;
}
