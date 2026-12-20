#ifndef AXIOM_CODEGEN_H
#define AXIOM_CODEGEN_H

#include "ast.h"

bool codegen_c(const Program *prog, const char *out_c_path, const char *rt_header_path);

#endif
