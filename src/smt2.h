#ifndef Z_SMT2_H
#define Z_SMT2_H

#include "ast.h"

bool emit_smt2_program(const Program *prog, const char *out_path);

#endif
