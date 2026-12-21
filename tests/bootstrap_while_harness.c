#include "z_rt.h"

static int64_t z_classify_byte(int64_t byte) {
    if (byte == 9 || byte == 10 || byte == 13 || byte == 32) return 0;
    if (byte >= 48 && byte <= 57) return 2;
    if ((byte >= 65 && byte <= 90) || (byte >= 97 && byte <= 122) || byte == 95) return 1;
    return 3;
}

#include "typed-while-lex.c"
#include "typed-lookahead-parser.c"
#include "typed-lookahead-search.c"

int main(void) {
    const int64_t source[] = {'a', '1', '_', ' ', '7', '+'};
    const int64_t text[] = {'d', 'e', 'f', ' ', 'd', 'e', 'f'};
    const int64_t tokens[] = {1, -1, -1, 0, 1, -1, -1};
    return z_next_def_start(text, 7, tokens, 7, 7, 0) != 0 ||
           z_next_def_start(text, 7, tokens, 7, 7, 3) != 4 ||
           z_next_def_start(text, 7, tokens, 7, 7, 5) != -1 ||
           z_last_def_start(text, 7, tokens, 7, 7) != 4 ||
           z_last_def_start(text, 7, tokens, 7, 3) != 0 ||
           z_token_length(source, 6, 6, 0) != 3 ||
           z_token_end(source, 6, 6, 0) != 3 ||
           z_token_length(source, 6, 6, 4) != 1 ||
           z_token_end(source, 6, 6, 5) != 6;
}
