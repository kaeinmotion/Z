#include "smt2.h"

static void smt2_emit_expr(FILE *f, const Expr *e);

static void smt2_declare_locals(FILE *f, const Stmt *s) {
    if (!s) return;
    switch (s->kind) {
        case STMT_LET:
            if (s->u.let_s.ann_type && (s->u.let_s.ann_type->kind == TY_I64 || s->u.let_s.ann_type->kind == TY_U64)) {
                fprintf(f, "(declare-const %s Int)\n", s->u.let_s.name);
            }
            break;
        case STMT_IF:
            for (int i = 0; i < s->u.if_s.then_count; i++) smt2_declare_locals(f, s->u.if_s.then_stmts[i]);
            for (int e = 0; e < s->u.if_s.elif_count; e++)
                for (int i = 0; i < s->u.if_s.elifs[e].stmt_count; i++) smt2_declare_locals(f, s->u.if_s.elifs[e].stmts[i]);
            for (int i = 0; i < s->u.if_s.else_count; i++) smt2_declare_locals(f, s->u.if_s.else_stmts[i]);
            break;
        case STMT_WHILE:
            for (int i = 0; i < s->u.while_s.body_count; i++) smt2_declare_locals(f, s->u.while_s.body[i]);
            break;
        case STMT_FOR_RANGE:
            fprintf(f, "(declare-const %s Int)\n", s->u.for_s.var_name);
            for (int i = 0; i < s->u.for_s.body_count; i++) smt2_declare_locals(f, s->u.for_s.body[i]);
            break;
        default:
            break;
    }
}

static void smt2_emit_expr(FILE *f, const Expr *e) {
    if (!e) { fprintf(f, "true"); return; }
    switch (e->kind) {
        case EXPR_INT:
            if (e->u.int_val < 0) fprintf(f, "(- %lld)", (long long)(-e->u.int_val));
            else fprintf(f, "%lld", (long long)e->u.int_val);
            break;
        case EXPR_FLOAT:
            fprintf(f, "%.17g", e->u.float_val);
            break;
        case EXPR_BOOL:
            fprintf(f, "%s", e->u.bool_val ? "true" : "false");
            break;
        case EXPR_STRING:
            fprintf(f, "\"%s\"", e->u.str_val ? e->u.str_val : "");
            break;
        case EXPR_VAR:
            fprintf(f, "%s", e->u.var.name);
            break;
        case EXPR_LEN:
            if (e->u.len.target->kind == EXPR_VAR) {
                fprintf(f, "%s__len", e->u.len.target->u.var.name);
            } else {
                fprintf(f, "0");
            }
            break;
        case EXPR_FIELD:
            smt2_emit_expr(f, e->u.field.target);
            fprintf(f, "__%s", e->u.field.field);
            break;
        case EXPR_UNARY:
            if (e->u.unary.op == UN_NEG) fprintf(f, "(- ");
            else fprintf(f, "(not ");
            smt2_emit_expr(f, e->u.unary.operand);
            fprintf(f, ")");
            break;
        case EXPR_BINARY: {
            const char *op = "+";
            switch (e->u.binary.op) {
                case BIN_ADD: op = "+"; break;
                case BIN_SUB: op = "-"; break;
                case BIN_MUL: op = "*"; break;
                case BIN_DIV:
                case BIN_IDIV: op = "div"; break;
                case BIN_MOD: op = "mod"; break;
                case BIN_EQ:  op = "="; break;
                case BIN_NE:  op = "distinct"; break;
                case BIN_LT:  op = "<"; break;
                case BIN_LE:  op = "<="; break;
                case BIN_GT:  op = ">"; break;
                case BIN_GE:  op = ">="; break;
                case BIN_AND: op = "and"; break;
                case BIN_OR:  op = "or"; break;
            }
            fprintf(f, "(%s ", op);
            smt2_emit_expr(f, e->u.binary.left);
            fprintf(f, " ");
            smt2_emit_expr(f, e->u.binary.right);
            fprintf(f, ")");
            break;
        }
        case EXPR_INDEX:
            fprintf(f, "(select ");
            smt2_emit_expr(f, e->u.index.target);
            fprintf(f, " ");
            smt2_emit_expr(f, e->u.index.index);
            fprintf(f, ")");
            break;
        case EXPR_CALL:
            fprintf(f, "(%s", e->u.call.name);
            for (int i = 0; i < e->u.call.arg_count; i++) {
                fprintf(f, " ");
                smt2_emit_expr(f, e->u.call.args[i]);
            }
            fprintf(f, ")");
            break;
    }
}

static void smt2_collect_obligations_stmt(FILE *f, const FuncDecl *fn, const Stmt *s, int *vc_idx) {
    if (!s) return;
    switch (s->kind) {
        case STMT_RETURN:
            if (s->u.return_s.value && fn->ens_count > 0) {
                for (int e = 0; e < fn->ens_count; e++) {
                    (*vc_idx)++;
                    fprintf(f, "; VC %d: ensures postcondition in %s (line %d)\n", *vc_idx, fn->name, s->loc.line);
                    fprintf(f, "(push 1)\n");
                    if (fn->ret_type && (fn->ret_type->kind == TY_I64 || fn->ret_type->kind == TY_U64)) {
                        fprintf(f, "(declare-const result Int)\n");
                        fprintf(f, "(assert (= result ");
                        smt2_emit_expr(f, s->u.return_s.value);
                        fprintf(f, "))\n");
                    } else if (fn->ret_type && fn->ret_type->kind == TY_BOOL) {
                        fprintf(f, "(declare-const result Bool)\n");
                        fprintf(f, "(assert (= result ");
                        smt2_emit_expr(f, s->u.return_s.value);
                        fprintf(f, "))\n");
                    }
                    fprintf(f, "(assert (not ");
                    smt2_emit_expr(f, fn->ensures_clauses[e]);
                    fprintf(f, "))\n");
                    fprintf(f, "(check-sat) ; expected: unsat\n");
                    fprintf(f, "(pop 1)\n\n");
                }
            }
            break;
        case STMT_ASSERT:
            (*vc_idx)++;
            fprintf(f, "; VC %d: assert in %s (line %d)\n", *vc_idx, fn->name, s->loc.line);
            fprintf(f, "(push 1)\n");
            fprintf(f, "(assert (not ");
            smt2_emit_expr(f, s->u.assert_s.cond);
            fprintf(f, "))\n");
            fprintf(f, "(check-sat) ; expected: unsat\n");
            fprintf(f, "(pop 1)\n\n");
            break;
        case STMT_IF:
            for (int i = 0; i < s->u.if_s.then_count; i++)
                smt2_collect_obligations_stmt(f, fn, s->u.if_s.then_stmts[i], vc_idx);
            for (int e = 0; e < s->u.if_s.elif_count; e++)
                for (int i = 0; i < s->u.if_s.elifs[e].stmt_count; i++)
                    smt2_collect_obligations_stmt(f, fn, s->u.if_s.elifs[e].stmts[i], vc_idx);
            for (int i = 0; i < s->u.if_s.else_count; i++)
                smt2_collect_obligations_stmt(f, fn, s->u.if_s.else_stmts[i], vc_idx);
            break;
        case STMT_WHILE:
            for (int k = 0; k < s->u.while_s.inv_count; k++) {
                (*vc_idx)++;
                fprintf(f, "; VC %d: while invariant in %s (line %d)\n", *vc_idx, fn->name, s->u.while_s.invariants[k]->loc.line);
                fprintf(f, "(push 1)\n(assert (not ");
                smt2_emit_expr(f, s->u.while_s.invariants[k]);
                fprintf(f, "))\n(check-sat) ; expected: unsat\n(pop 1)\n\n");
            }
            if (s->u.while_s.decreases) {
                (*vc_idx)++;
                fprintf(f, "; VC %d: while termination non-negative in %s (line %d)\n", *vc_idx, fn->name, s->u.while_s.decreases->loc.line);
                fprintf(f, "(push 1)\n(assert (< ");
                smt2_emit_expr(f, s->u.while_s.decreases);
                fprintf(f, " 0))\n(check-sat) ; expected: unsat\n(pop 1)\n\n");
            }
            for (int i = 0; i < s->u.while_s.body_count; i++)
                smt2_collect_obligations_stmt(f, fn, s->u.while_s.body[i], vc_idx);
            break;
        case STMT_FOR_RANGE:
            for (int k = 0; k < s->u.for_s.inv_count; k++) {
                (*vc_idx)++;
                fprintf(f, "; VC %d: for invariant in %s (line %d)\n", *vc_idx, fn->name, s->u.for_s.invariants[k]->loc.line);
                fprintf(f, "(push 1)\n(assert (not ");
                smt2_emit_expr(f, s->u.for_s.invariants[k]);
                fprintf(f, "))\n(check-sat) ; expected: unsat\n(pop 1)\n\n");
            }
            for (int i = 0; i < s->u.for_s.body_count; i++)
                smt2_collect_obligations_stmt(f, fn, s->u.for_s.body[i], vc_idx);
            break;
        default:
            break;
    }
}

bool emit_smt2_program(const Program *prog, const char *out_path) {
    FILE *f = fopen(out_path, "w");
    if (!f) return false;

    fprintf(f, "; ============================================================\n");
    fprintf(f, "; SMT-LIB2 Verification Conditions generated by zc (z compiler)\n");
    fprintf(f, "; Solve with: z3 <file.smt2>  or  cvc5 <file.smt2>\n");
    fprintf(f, "; Every check-sat should return 'unsat' (proof holds).\n");
    fprintf(f, "; ============================================================\n");
    fprintf(f, "(set-logic ALL)\n\n");

    int vc_idx = 0;
    for (int i = 0; i < prog->func_count; i++) {
        const FuncDecl *fn = prog->funcs[i];
        fprintf(f, "; --- Function: %s ---\n", fn->name);
        fprintf(f, "(push 1)\n");
        for (int p = 0; p < fn->param_count; p++) {
            const Param *pm = &fn->params[p];
            if (pm->type->kind == TY_I64) {
                fprintf(f, "(declare-const %s Int)\n", pm->name);
                fprintf(f, "(assert (and (>= %s (- 9223372036854775808)) (<= %s 9223372036854775807)))\n", pm->name, pm->name);
            } else if (pm->type->kind == TY_U64) {
                fprintf(f, "(declare-const %s Int)\n", pm->name);
                fprintf(f, "(assert (and (>= %s 0) (<= %s 18446744073709551615)))\n", pm->name, pm->name);
            } else if (pm->type->kind == TY_SLICE || pm->type->kind == TY_MUT_SLICE) {
                fprintf(f, "(declare-const %s__len Int)\n", pm->name);
                fprintf(f, "(assert (>= %s__len 0))\n", pm->name);
            }
        }
        for (int b = 0; b < fn->body_count; b++) {
            smt2_declare_locals(f, fn->body[b]);
        }
        for (int r = 0; r < fn->req_count; r++) {
            fprintf(f, "(assert ");
            smt2_emit_expr(f, fn->requires_clauses[r]);
            fprintf(f, ") ; requires\n");
        }
        for (int b = 0; b < fn->body_count; b++) {
            smt2_collect_obligations_stmt(f, fn, fn->body[b], &vc_idx);
        }
        fprintf(f, "(pop 1)\n\n");
    }

    bool ok = !ferror(f);
    if (fclose(f) != 0) ok = false;
    return ok;
}
