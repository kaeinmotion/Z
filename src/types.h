#ifndef AXIOM_TYPES_H
#define AXIOM_TYPES_H

#include "ast.h"

bool typecheck_program(Arena *arena, Program *prog, DiagList *diags);
bool types_equal(const Type *a, const Type *b);
const char *type_name(const Type *t);

#endif
