#ifndef AXIOM_LEXER_H
#define AXIOM_LEXER_H

#include "common.h"

typedef enum {
    TOK_EOF = 0,
    TOK_NEWLINE,
    TOK_INDENT,
    TOK_DEDENT,

    TOK_IDENT,
    TOK_INT,
    TOK_FLOAT,
    TOK_STRING,

    /* Keywords */
    TOK_DEF,
    TOK_STRUCT,
    TOK_IMPORT,
    TOK_RETURN,
    TOK_IF,
    TOK_ELIF,
    TOK_ELSE,
    TOK_WHILE,
    TOK_FOR,
    TOK_IN,
    TOK_RANGE,
    TOK_BREAK,
    TOK_CONTINUE,
    TOK_PASS,
    TOK_REQUIRES,
    TOK_ENSURES,
    TOK_INVARIANT,
    TOK_DECREASES,
    TOK_ASSERT,
    TOK_AND,
    TOK_OR,
    TOK_NOT,
    TOK_TRUE,
    TOK_FALSE,
    TOK_MUT,
    TOK_SLICE,

    /* Types */
    TOK_I64,
    TOK_U64,
    TOK_F64,
    TOK_BOOL,
    TOK_STR,
    TOK_VOID,

    /* Punctuation & Operators */
    TOK_LPAREN,
    TOK_RPAREN,
    TOK_LBRACKET,
    TOK_RBRACKET,
    TOK_COLON,
    TOK_COMMA,
    TOK_DOT,
    TOK_ARROW,   /* -> */
    TOK_AT,      /* @ */

    TOK_ASSIGN,  /* = */
    TOK_PLUS_EQ, /* += */
    TOK_MINUS_EQ,/* -= */
    TOK_STAR_EQ, /* *= */

    TOK_PLUS,
    TOK_MINUS,
    TOK_STAR,
    TOK_SLASH,
    TOK_SLASH_SLASH, /* // */
    TOK_PERCENT,

    TOK_EQ,      /* == */
    TOK_NE,      /* != */
    TOK_LT,      /* < */
    TOK_LE,      /* <= */
    TOK_GT,      /* > */
    TOK_GE       /* >= */
} TokenKind;

typedef struct {
    TokenKind kind;
    SrcLoc loc;
    const char *text;
    int len;
    int64_t int_val;
    double float_val;
} Token;

typedef struct {
    Token *items;
    int count;
    int cap;
} TokenList;

bool lex_source(Arena *arena, const char *filename, const char *src, TokenList *out, DiagList *diags);
const char *token_kind_name(TokenKind k);

#endif
