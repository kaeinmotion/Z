#include "z_rt.h"
#include "typed-search-lex.c"

int main(void) {
    const int64_t tokens[] = {0, -1, 2, 0, 3};
    return z_next_token_start(tokens, 5, 5, 0) != 2 ||
           z_next_token_start(tokens, 5, 5, 3) != 4 ||
           z_next_token_start(tokens, 5, 5, 5) != -1;
}
