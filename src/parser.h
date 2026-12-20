#ifndef AXIOM_PARSER_H
#define AXIOM_PARSER_H

#include "lexer.h"
#include "ast.h"

Program *parse_program(Arena *arena, const TokenList *tokens, DiagList *diags);

#endif
