#include "lexer.h"
#include <ctype.h>
#include <errno.h>

static void tok_push(TokenList *out, Token t) {
    if (out->count >= out->cap) {
        out->cap = out->cap ? out->cap * 2 : 256;
        out->items = (Token *)realloc(out->items, (size_t)out->cap * sizeof(Token));
    }
    out->items[out->count++] = t;
}

static TokenKind keyword_or_ident(const char *s, int len) {
    struct { const char *kw; TokenKind kind; } table[] = {
        {"def", TOK_DEF},
        {"struct", TOK_STRUCT},
        {"import", TOK_IMPORT},
        {"return", TOK_RETURN},
        {"if", TOK_IF},
        {"elif", TOK_ELIF},
        {"else", TOK_ELSE},
        {"while", TOK_WHILE},
        {"for", TOK_FOR},
        {"in", TOK_IN},
        {"range", TOK_RANGE},
        {"break", TOK_BREAK},
        {"continue", TOK_CONTINUE},
        {"pass", TOK_PASS},
        {"requires", TOK_REQUIRES},
        {"ensures", TOK_ENSURES},
        {"invariant", TOK_INVARIANT},
        {"decreases", TOK_DECREASES},
        {"assert", TOK_ASSERT},
        {"and", TOK_AND},
        {"or", TOK_OR},
        {"not", TOK_NOT},
        {"True", TOK_TRUE},
        {"False", TOK_FALSE},
        {"mut", TOK_MUT},
        {"slice", TOK_SLICE},
        {"i64", TOK_I64},
        {"u64", TOK_U64},
        {"f64", TOK_F64},
        {"bool", TOK_BOOL},
        {"str", TOK_STR},
        {"void", TOK_VOID},
    };
    for (size_t i = 0; i < sizeof(table) / sizeof(table[0]); i++) {
        if ((int)strlen(table[i].kw) == len && memcmp(s, table[i].kw, (size_t)len) == 0) {
            return table[i].kind;
        }
    }
    return TOK_IDENT;
}

bool lex_source(Arena *arena, const char *filename, const char *src, TokenList *out, DiagList *diags) {
    memset(out, 0, sizeof(*out));
    int indent_stack[256];
    int indent_top = 0;
    indent_stack[0] = 0;

    int line = 1;
    const char *p = src;
    int paren_depth = 0;
    bool at_line_start = true;

    while (*p != '\0') {
        if (at_line_start && paren_depth == 0) {
            int spaces = 0;
            const char *ls = p;
            while (*p == ' ' || *p == '\t') {
                if (*p == '\t') {
                    diag_push(diags, DIAG_ERROR, (SrcLoc){filename, line, (int)(p - ls) + 1},
                              "E_LEX_TAB", "Tabs are not allowed in z; use spaces for deterministic indentation", NULL);
                    return false;
                }
                spaces++;
                p++;
            }
            /* Skip blank lines and comment-only lines */
            if (*p == '\r' || *p == '\n' || *p == '#') {
                if (*p == '#') {
                    while (*p != '\0' && *p != '\n') p++;
                }
                if (*p == '\r') p++;
                if (*p == '\n') { p++; line++; }
                continue;
            }
            if (*p == '\0') break;

            int cur_indent = indent_stack[indent_top];
            if (spaces > cur_indent) {
                if (indent_top + 1 >= 256) {
                    diag_push(diags, DIAG_ERROR, (SrcLoc){filename, line, 1},
                              "E_LEX_INDENT", "Maximum indentation depth exceeded", NULL);
                    return false;
                }
                indent_stack[++indent_top] = spaces;
                tok_push(out, (Token){TOK_INDENT, {filename, line, 1}, "", 0, 0, 0.0});
            } else {
                while (spaces < indent_stack[indent_top]) {
                    indent_top--;
                    tok_push(out, (Token){TOK_DEDENT, {filename, line, 1}, "", 0, 0, 0.0});
                }
                if (spaces != indent_stack[indent_top]) {
                    diag_push(diags, DIAG_ERROR, (SrcLoc){filename, line, 1},
                              "E_LEX_DEDENT", "Inconsistent dedent level", NULL);
                    return false;
                }
            }
            at_line_start = false;
        }

        /* Skip inline spaces */
        const char *line_begin = p;
        while (*p == ' ' || *p == '\t') p++;

        if (*p == '#') {
            while (*p != '\0' && *p != '\n') p++;
        }

        if (*p == '\r') p++;
        if (*p == '\n') {
            if (paren_depth == 0) {
                tok_push(out, (Token){TOK_NEWLINE, {filename, line, (int)(p - line_begin) + 1}, "\\n", 2, 0, 0.0});
                at_line_start = true;
            }
            p++;
            line++;
            continue;
        }
        if (*p == '\0') break;

        SrcLoc loc = {filename, line, 1};
        char c = *p;

        /* String literals */
        if (c == '"') {
            p++; /* skip opening quote */
            const char *start = p;
            while (*p != '\0' && *p != '"' && *p != '\n') {
                if (*p == '\\' && p[1] != '\0') p++;
                p++;
            }
            if (*p != '"') {
                diag_push(diags, DIAG_ERROR, loc, "E_LEX_STR", "Unterminated string literal", NULL);
                return false;
            }
            int len = (int)(p - start);
            char *txt = arena_strdup(arena, start, (size_t)len);
            p++; /* skip closing quote */
            tok_push(out, (Token){TOK_STRING, loc, txt, len, 0, 0.0});
            continue;
        }

        /* Numbers */
        if (isdigit((unsigned char)c)) {
            const char *start = p;
            bool is_float = false;
            while (isdigit((unsigned char)*p)) p++;
            if (*p == '.' && isdigit((unsigned char)p[1])) {
                is_float = true;
                p++;
                while (isdigit((unsigned char)*p)) p++;
            }
            if (*p == 'e' || *p == 'E') {
                is_float = true;
                p++;
                if (*p == '+' || *p == '-') p++;
                while (isdigit((unsigned char)*p)) p++;
            }
            int len = (int)(p - start);
            char *txt = arena_strdup(arena, start, (size_t)len);
            Token t = {is_float ? TOK_FLOAT : TOK_INT, loc, txt, len, 0, 0.0};
            if (is_float) {
                t.float_val = strtod(txt, NULL);
            } else {
                errno = 0;
                t.int_val = strtoll(txt, NULL, 10);
                if (errno == ERANGE) {
                    diag_push_hint(diags, DIAG_ERROR, loc, "E_LEX_INT_RANGE",
                                   "Integer literal overflows signed 64-bit range", txt,
                                   "Use a value within [-9223372036854775808, 9223372036854775807]");
                    return false;
                }
            }
            tok_push(out, t);
            continue;
        }

        /* Identifiers / Keywords */
        if (isalpha((unsigned char)c) || c == '_') {
            const char *start = p;
            while (isalnum((unsigned char)*p) || *p == '_') p++;
            int len = (int)(p - start);
            char *txt = arena_strdup(arena, start, (size_t)len);
            TokenKind k = keyword_or_ident(txt, len);
            tok_push(out, (Token){k, loc, txt, len, 0, 0.0});
            continue;
        }

        /* Two-char operators */
        if (c == '-' && p[1] == '>') { tok_push(out, (Token){TOK_ARROW, loc, "->", 2, 0, 0.0}); p += 2; continue; }
        if (c == '/' && p[1] == '/') { tok_push(out, (Token){TOK_SLASH_SLASH, loc, "//", 2, 0, 0.0}); p += 2; continue; }
        if (c == '=' && p[1] == '=') { tok_push(out, (Token){TOK_EQ, loc, "==", 2, 0, 0.0}); p += 2; continue; }
        if (c == '!' && p[1] == '=') { tok_push(out, (Token){TOK_NE, loc, "!=", 2, 0, 0.0}); p += 2; continue; }
        if (c == '<' && p[1] == '=') { tok_push(out, (Token){TOK_LE, loc, "<=", 2, 0, 0.0}); p += 2; continue; }
        if (c == '>' && p[1] == '=') { tok_push(out, (Token){TOK_GE, loc, ">=", 2, 0, 0.0}); p += 2; continue; }
        if (c == '+' && p[1] == '=') { tok_push(out, (Token){TOK_PLUS_EQ, loc, "+=", 2, 0, 0.0}); p += 2; continue; }
        if (c == '-' && p[1] == '=') { tok_push(out, (Token){TOK_MINUS_EQ, loc, "-=", 2, 0, 0.0}); p += 2; continue; }
        if (c == '*' && p[1] == '=') { tok_push(out, (Token){TOK_STAR_EQ, loc, "*=", 2, 0, 0.0}); p += 2; continue; }

        /* Single-char tokens */
        TokenKind sk = TOK_EOF;
        switch (c) {
            case '(': sk = TOK_LPAREN; paren_depth++; break;
            case ')': sk = TOK_RPAREN; if (paren_depth > 0) paren_depth--; break;
            case '[': sk = TOK_LBRACKET; paren_depth++; break;
            case ']': sk = TOK_RBRACKET; if (paren_depth > 0) paren_depth--; break;
            case ':': sk = TOK_COLON; break;
            case ',': sk = TOK_COMMA; break;
            case '.': sk = TOK_DOT; break;
            case '@': sk = TOK_AT; break;
            case '=': sk = TOK_ASSIGN; break;
            case '+': sk = TOK_PLUS; break;
            case '-': sk = TOK_MINUS; break;
            case '*': sk = TOK_STAR; break;
            case '/': sk = TOK_SLASH; break;
            case '%': sk = TOK_PERCENT; break;
            case '<': sk = TOK_LT; break;
            case '>': sk = TOK_GT; break;
            default:
                diag_push(diags, DIAG_ERROR, loc, "E_LEX_CHAR", "Unexpected character in source", NULL);
                return false;
        }
        tok_push(out, (Token){sk, loc, arena_strdup(arena, p, 1), 1, 0, 0.0});
        p++;
    }

    if (out->count > 0 && out->items[out->count - 1].kind != TOK_NEWLINE &&
        out->items[out->count - 1].kind != TOK_DEDENT) {
        tok_push(out, (Token){TOK_NEWLINE, {filename, line, 1}, "\\n", 2, 0, 0.0});
    }
    while (indent_top > 0) {
        indent_top--;
        tok_push(out, (Token){TOK_DEDENT, {filename, line, 1}, "", 0, 0, 0.0});
    }
    tok_push(out, (Token){TOK_EOF, {filename, line, 1}, "", 0, 0, 0.0});
    return true;
}

const char *token_kind_name(TokenKind k) {
    switch (k) {
        case TOK_EOF: return "EOF";
        case TOK_NEWLINE: return "NEWLINE";
        case TOK_INDENT: return "INDENT";
        case TOK_DEDENT: return "DEDENT";
        case TOK_IDENT: return "IDENT";
        case TOK_INT: return "INT";
        case TOK_FLOAT: return "FLOAT";
        case TOK_DEF: return "def";
        case TOK_RETURN: return "return";
        case TOK_IF: return "if";
        case TOK_ELIF: return "elif";
        case TOK_ELSE: return "else";
        case TOK_WHILE: return "while";
        case TOK_FOR: return "for";
        case TOK_IN: return "in";
        case TOK_RANGE: return "range";
        case TOK_REQUIRES: return "requires";
        case TOK_ENSURES: return "ensures";
        case TOK_INVARIANT: return "invariant";
        case TOK_DECREASES: return "decreases";
        case TOK_ASSERT: return "assert";
        default: return "TOKEN";
    }
}
