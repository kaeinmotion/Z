#ifndef AXIOM_PROVER_H
#define AXIOM_PROVER_H

#include "ast.h"

typedef struct {
    int total_obligations;
    int proven_bounds;
    int proven_overflow;
    int proven_divzero;
    int proven_contracts;
    int proven_invariants;
    int proven_termination;
    int proven_assertions;
    int proven_ownership;
} ProofStats;

bool prove_program(Arena *arena, Program *prog, DiagList *diags, ProofStats *stats);

#endif
