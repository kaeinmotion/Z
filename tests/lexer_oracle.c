#include "lexer.h"

int main(int argc, char **argv) {
    if (argc != 2) return 2;
    FILE *file = fopen(argv[1], "rb");
    if (!file) return 2;
    if (fseek(file, 0, SEEK_END) != 0) return 2;
    long length = ftell(file);
    if (length < 0 || fseek(file, 0, SEEK_SET) != 0) return 2;
    char *source = (char *)malloc((size_t)length + 1);
    if (!source) return 2;
    size_t read = fread(source, 1, (size_t)length, file);
    fclose(file);
    if (read != (size_t)length) return 2;
    source[read] = '\0';

    Arena arena = {0};
    DiagList diagnostics = {0};
    TokenList tokens = {0};
    if (!lex_source(&arena, argv[1], source, &tokens, &diagnostics)) return 1;
    for (int i = 0; i < tokens.count; i++) {
        printf("%d\n%d\n%d\n", (int)tokens.items[i].kind,
               tokens.items[i].loc.line, tokens.items[i].loc.col);
    }
    free(tokens.items);
    free(diagnostics.items);
    arena_free(&arena);
    free(source);
    return 0;
}
