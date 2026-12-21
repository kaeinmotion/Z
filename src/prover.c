#include "prover.h"
#include <stdio.h>

#define MAX_VARS 64
typedef __int128 i128;

#define DBM_INF ((i128)1 << 100)
#define I64_MIN_128 ((i128)INT64_MIN)
#define I64_MAX_128 ((i128)INT64_MAX)
#define U64_MAX_128 ((i128)UINT64_MAX)

typedef struct {
    i128 lo;
    i128 hi;
} Interval;

static Interval iv_make(i128 lo, i128 hi) { return (Interval){lo, hi}; }
static i128 i128_min(i128 a, i128 b) { return a < b ? a : b; }
static i128 i128_max(i128 a, i128 b) { return a > b ? a : b; }

static void format_i128(i128 v, char *buf, size_t sz) {
    if (v <= -DBM_INF / 2) { snprintf(buf, sz, "-inf"); return; }
    if (v >= DBM_INF / 2)  { snprintf(buf, sz, "+inf"); return; }
    if (v == 0) { snprintf(buf, sz, "0"); return; }
    char tmp[64];
    int idx = 0;
    bool neg = v < 0;
    unsigned __int128 uv = neg ? (unsigned __int128)(-v) : (unsigned __int128)v;
    while (uv > 0 && idx < 60) {
        tmp[idx++] = (char)('0' + (int)(uv % 10));
        uv /= 10;
    }
    int pos = 0;
    if (neg && pos < (int)sz - 1) buf[pos++] = '-';
    while (idx > 0 && pos < (int)sz - 1) buf[pos++] = tmp[--idx];
    buf[pos] = '\0';
}

typedef enum {
    OWN_NONE = 0,
    OWN_BORROWED,
    OWN_ALIVE,
    OWN_FREED,
    OWN_MAYBE_FREED
} OwnState;

typedef struct {
    i128 m[MAX_VARS][MAX_VARS]; /* m[i][j] = upper bound on v_i - v_j */
    OwnState own[MAX_VARS];     /* Ownership state for slice$len slots */
    int nvars;
    bool infeasible;
} DBMState;

typedef struct LoopFlow {
    DBMState breaks;
    DBMState continues;
    struct LoopFlow *parent;
} LoopFlow;

typedef struct {
    const char *names[MAX_VARS];
    Type *types[MAX_VARS];
    int count; /* 0 is always constant ZERO */
} VarTable;

typedef struct {
    Arena *arena;
    Program *prog;
    DiagList *diags;
    ProofStats *stats;
    FuncDecl *cur_func;
    VarTable vt;
    int dec_v1;
    int dec_v2;
    int dec_var;
    LoopFlow *loop;
} Prover;


static void dbm_init(DBMState *s, int nvars) {
    s->nvars = nvars;
    s->infeasible = false;
    for (int i = 0; i < MAX_VARS; i++) {
        s->own[i] = OWN_NONE;
        for (int j = 0; j < MAX_VARS; j++) {
            s->m[i][j] = (i == j) ? 0 : DBM_INF;
        }
    }
}

static void dbm_close(DBMState *s) {
    if (s->infeasible) return;
    int n = s->nvars;
    for (int k = 0; k < n; k++) {
        for (int i = 0; i < n; i++) {
            if (s->m[i][k] >= DBM_INF / 2) continue;
            for (int j = 0; j < n; j++) {
                if (s->m[k][j] >= DBM_INF / 2) continue;
                i128 sum = s->m[i][k] + s->m[k][j];
                if (sum < s->m[i][j]) {
                    s->m[i][j] = sum;
                }
            }
            if (s->m[i][i] < 0) {
                s->infeasible = true;
                return;
            }
        }
    }
}

static void dbm_add_constraint(DBMState *s, int i, int j, i128 c) {
    if (s->infeasible || i < 0 || j < 0 || i >= s->nvars || j >= s->nvars) return;
    if (c < s->m[i][j]) {
        s->m[i][j] = c;
        dbm_close(s);
    }
}

static Interval dbm_get_interval(const DBMState *s, int v) {
    if (s->infeasible) return iv_make(1, 0); /* empty */
    if (v == 0) return iv_make(0, 0);
    i128 hi = s->m[v][0];
    i128 lo = (s->m[0][v] >= DBM_INF / 2) ? -DBM_INF : -s->m[0][v];
    return iv_make(lo, hi);
}

static void dbm_havoc(DBMState *s, int v) {
    if (s->infeasible || v <= 0 || v >= s->nvars) return;
    for (int i = 0; i < s->nvars; i++) {
        if (i != v) {
            s->m[v][i] = DBM_INF;
            s->m[i][v] = DBM_INF;
        }
    }
    s->m[v][v] = 0;
}

static void dbm_join(DBMState *dst, const DBMState *a, const DBMState *b) {
    if (a->infeasible) { *dst = *b; return; }
    if (b->infeasible) { *dst = *a; return; }
    dst->nvars = i128_max(a->nvars, b->nvars);
    dst->infeasible = false;
    for (int i = 0; i < dst->nvars; i++) {
        if (a->own[i] == b->own[i]) dst->own[i] = a->own[i];
        else if (a->own[i] == OWN_NONE) dst->own[i] = b->own[i];
        else if (b->own[i] == OWN_NONE) dst->own[i] = a->own[i];
        else dst->own[i] = OWN_MAYBE_FREED;
        for (int j = 0; j < dst->nvars; j++) {
            dst->m[i][j] = i128_max(a->m[i][j], b->m[i][j]);
        }
    }
}

static LoopFlow *enter_loop(Prover *pr, int nvars) {
    LoopFlow *flow = arena_alloc(pr->arena, sizeof(*flow));
    dbm_init(&flow->breaks, nvars);
    dbm_init(&flow->continues, nvars);
    flow->breaks.infeasible = true;
    flow->continues.infeasible = true;
    flow->parent = pr->loop;
    pr->loop = flow;
    return flow;
}

static bool check_loop_ownership(Prover *pr, const DBMState *entry,
                                 const DBMState *back, const DBMState *exits,
                                 SrcLoc loc) {
    for (int i = 1; i < pr->vt.count; i++) {
        OwnState initial = entry->own[i];
        if ((!back->infeasible && (back->own[i] == OWN_ALIVE || back->own[i] == OWN_MAYBE_FREED) &&
             initial == OWN_NONE) ||
            (!exits->infeasible && (exits->own[i] == OWN_ALIVE || exits->own[i] == OWN_MAYBE_FREED) &&
             initial == OWN_NONE)) {
            diag_push(pr->diags, DIAG_PROOF_FAILED, loc, "E_PROOF_LEAK",
                      "Loop-local slice may escape without being freed", pr->vt.names[i]);
            return false;
        }
        if (!back->infeasible && initial != OWN_NONE && back->own[i] != initial) {
            diag_push(pr->diags, DIAG_PROOF_FAILED, loc, "E_PROOF_OWNERSHIP",
                      "Slice ownership must be preserved across loop iterations", pr->vt.names[i]);
            return false;
        }
    }
    return true;
}

static int vt_find(const VarTable *vt, const char *name) {
    for (int i = 1; i < vt->count; i++) {
        if (strcmp(vt->names[i], name) == 0) return i;
    }
    return -1;
}

static int vt_get_or_add(Prover *pr, DBMState *s, const char *name, Type *t) {
    int idx = vt_find(&pr->vt, name);
    if (idx >= 0) return idx;
    if (pr->vt.count >= MAX_VARS) {
        diag_push(pr->diags, DIAG_ERROR, (SrcLoc){NULL, 0, 0}, "E_PROVER_VARS", "Too many variables for formal prover", name);
        return -1;
    }
    idx = pr->vt.count++;
    pr->vt.names[idx] = name;
    pr->vt.types[idx] = t;
    if (s->nvars < pr->vt.count) s->nvars = pr->vt.count;
    if (t && t->kind == TY_U64) {
        dbm_add_constraint(s, 0, idx, 0); /* v >= 0 */
        dbm_add_constraint(s, idx, 0, U64_MAX_128);
    } else if (t && t->kind == TY_I64) {
        dbm_add_constraint(s, 0, idx, -I64_MIN_128);
        dbm_add_constraint(s, idx, 0, I64_MAX_128);
    }
    return idx;
}

static int vt_len_var(Prover *pr, DBMState *s, const char *slice_name) {
    size_t l = strlen(slice_name) + 5;
    char *buf = (char *)arena_alloc(pr->arena, l);
    snprintf(buf, l, "%s$len", slice_name);
    int idx = vt_find(&pr->vt, buf);
    if (idx >= 0) return idx;
    static Type ty_i64_local = {TY_I64, NULL, NULL, NULL};
    idx = vt_get_or_add(pr, s, buf, &ty_i64_local);
    if (idx >= 0) {
        dbm_add_constraint(s, 0, idx, 0); /* len >= 0 */
    }
    return idx;
}

static const char *make_cex(Prover *pr, const char *label, Interval iv) {
    char b1[64], b2[64];
    format_i128(iv.lo, b1, sizeof(b1));
    format_i128(iv.hi, b2, sizeof(b2));
    char *out = (char *)arena_alloc(pr->arena, 192);
    snprintf(out, 192, "%s in [%s, %s]", label, b1, b2);
    return out;
}

static FuncDecl *find_func(Program *prog, const char *name) {
    for (int i = 0; i < prog->func_count; i++) {
        if (strcmp(prog->funcs[i]->name, name) == 0) return prog->funcs[i];
    }
    return NULL;
}

static bool as_linear(Prover *pr, DBMState *s, const Expr *e, int *out_var, i128 *out_off);
static Interval eval_interval(Prover *pr, const DBMState *s, const Expr *e);
static bool prove_expr(Prover *pr, DBMState *s, const Expr *e);

static bool expr_calls_name(const Expr *expr, const char *name) {
    if (!expr) return false;
    switch (expr->kind) {
        case EXPR_CALL:
            if (strcmp(expr->u.call.name, name) == 0) return true;
            for (int i = 0; i < expr->u.call.arg_count; i++) {
                if (expr_calls_name(expr->u.call.args[i], name)) return true;
            }
            return false;
        case EXPR_UNARY:
            return expr_calls_name(expr->u.unary.operand, name);
        case EXPR_BINARY:
            return expr_calls_name(expr->u.binary.left, name) ||
                   expr_calls_name(expr->u.binary.right, name);
        case EXPR_INDEX:
            return expr_calls_name(expr->u.index.target, name) ||
                   expr_calls_name(expr->u.index.index, name);
        case EXPR_LEN:
            return expr_calls_name(expr->u.len.target, name);
        case EXPR_FIELD:
            return expr_calls_name(expr->u.field.target, name);
        default:
            return false;
    }
}

static bool block_calls_name(Stmt **stmts, int count, const char *name);

static bool stmt_calls_name(const Stmt *stmt, const char *name) {
    switch (stmt->kind) {
        case STMT_LET:
            return expr_calls_name(stmt->u.let_s.init, name);
        case STMT_ASSIGN:
            return expr_calls_name(stmt->u.assign_s.target, name) ||
                   expr_calls_name(stmt->u.assign_s.value, name);
        case STMT_EXPR:
            return expr_calls_name(stmt->u.expr_s.expr, name);
        case STMT_RETURN:
            return expr_calls_name(stmt->u.return_s.value, name);
        case STMT_IF:
            if (expr_calls_name(stmt->u.if_s.cond, name) ||
                block_calls_name(stmt->u.if_s.then_stmts, stmt->u.if_s.then_count, name) ||
                block_calls_name(stmt->u.if_s.else_stmts, stmt->u.if_s.else_count, name)) return true;
            for (int i = 0; i < stmt->u.if_s.elif_count; i++) {
                if (expr_calls_name(stmt->u.if_s.elifs[i].cond, name) ||
                    block_calls_name(stmt->u.if_s.elifs[i].stmts, stmt->u.if_s.elifs[i].stmt_count, name)) return true;
            }
            return false;
        case STMT_WHILE:
            if (expr_calls_name(stmt->u.while_s.cond, name) ||
                block_calls_name(stmt->u.while_s.body, stmt->u.while_s.body_count, name)) return true;
            for (int i = 0; i < stmt->u.while_s.inv_count; i++) {
                if (expr_calls_name(stmt->u.while_s.invariants[i], name)) return true;
            }
            return false;
        case STMT_FOR_RANGE:
            if (expr_calls_name(stmt->u.for_s.start, name) ||
                expr_calls_name(stmt->u.for_s.end, name) ||
                block_calls_name(stmt->u.for_s.body, stmt->u.for_s.body_count, name)) return true;
            return false;
        case STMT_ASSERT:
            return expr_calls_name(stmt->u.assert_s.cond, name);
        default:
            return false;
    }
}

static bool block_calls_name(Stmt **stmts, int count, const char *name) {
    for (int i = 0; i < count; i++) {
        if (stmt_calls_name(stmts[i], name)) return true;
    }
    return false;
}

static bool func_calls_name(const FuncDecl *fn, const char *name) {
    for (int i = 0; i < fn->req_count; i++) {
        if (expr_calls_name(fn->requires_clauses[i], name)) return true;
    }
    return block_calls_name(fn->body, fn->body_count, name);
}

static bool func_reaches(Program *prog, FuncDecl *from, FuncDecl *target, bool *visited) {
    int index = -1;
    for (int i = 0; i < prog->func_count; i++) {
        if (prog->funcs[i] == from) { index = i; break; }
    }
    if (index < 0 || visited[index]) return false;
    visited[index] = true;
    for (int i = 0; i < prog->func_count; i++) {
        FuncDecl *callee = prog->funcs[i];
        if (!func_calls_name(from, callee->name)) continue;
        if (callee == target || func_reaches(prog, callee, target, visited)) return true;
    }
    return false;
}

static bool is_recursive_func(Program *prog, FuncDecl *fn) {
    bool visited[prog->func_count ? prog->func_count : 1];
    memset(visited, 0, sizeof(visited));
    return func_reaches(prog, fn, fn, visited);
}

static bool is_recursive_call(Program *prog, FuncDecl *caller, FuncDecl *callee) {
    if (caller == callee) return true;
    bool visited[prog->func_count ? prog->func_count : 1];
    memset(visited, 0, sizeof(visited));
    return func_reaches(prog, callee, caller, visited);
}

static Expr *substitute_call_args(Prover *pr, const FuncDecl *callee, const Expr *call, const Expr *expr) {
    if (!expr) return NULL;
    if (expr->kind == EXPR_VAR) {
        for (int i = 0; i < callee->param_count; i++) {
            if (strcmp(expr->u.var.name, callee->params[i].name) == 0) return call->u.call.args[i];
        }
        return (Expr *)expr;
    }
    Expr *copy = (Expr *)arena_alloc(pr->arena, sizeof(Expr));
    *copy = *expr;
    switch (expr->kind) {
        case EXPR_UNARY:
            copy->u.unary.operand = substitute_call_args(pr, callee, call, expr->u.unary.operand);
            break;
        case EXPR_BINARY:
            copy->u.binary.left = substitute_call_args(pr, callee, call, expr->u.binary.left);
            copy->u.binary.right = substitute_call_args(pr, callee, call, expr->u.binary.right);
            break;
        case EXPR_CALL:
            if (expr->u.call.arg_count > 0) {
                Expr **args = (Expr **)arena_alloc(pr->arena, (size_t)expr->u.call.arg_count * sizeof(Expr *));
                for (int i = 0; i < expr->u.call.arg_count; i++) {
                    args[i] = substitute_call_args(pr, callee, call, expr->u.call.args[i]);
                }
                copy->u.call.args = args;
            }
            break;
        case EXPR_INDEX:
            copy->u.index.target = substitute_call_args(pr, callee, call, expr->u.index.target);
            copy->u.index.index = substitute_call_args(pr, callee, call, expr->u.index.index);
            break;
        case EXPR_LEN:
            copy->u.len.target = substitute_call_args(pr, callee, call, expr->u.len.target);
            break;
        case EXPR_FIELD:
            copy->u.field.target = substitute_call_args(pr, callee, call, expr->u.field.target);
            break;
        default:
            break;
    }
    return copy;
}

static bool metric_is_strictly_smaller(Prover *pr, const DBMState *s, const Expr *after, const Expr *before) {
    int after_var, before_var;
    i128 after_offset, before_offset;
    if (as_linear(pr, (DBMState *)s, after, &after_var, &after_offset) &&
        as_linear(pr, (DBMState *)s, before, &before_var, &before_offset)) {
        return s->m[after_var][before_var] <= before_offset - after_offset - 1;
    }
    Interval after_iv = eval_interval(pr, s, after);
    Interval before_iv = eval_interval(pr, s, before);
    return after_iv.hi < before_iv.lo;
}

static bool prove_recursive_call_termination(Prover *pr, DBMState *s, const Expr *call, FuncDecl *callee) {
    FuncDecl *caller = pr->cur_func;
    if (!caller->decreases || !callee->decreases) {
        diag_push_hint(pr->diags, DIAG_PROOF_FAILED, call->loc, "E_PROOF_TERM",
                       "Recursive call is missing a function decreases metric", callee->name,
                       "Add an integer decreases expression to every function in the recursive call cycle");
        return false;
    }

    Expr *after = substitute_call_args(pr, callee, call, callee->decreases);
    if (!prove_expr(pr, s, caller->decreases)) return false;

    Interval before_iv = eval_interval(pr, s, caller->decreases);
    Interval after_iv = eval_interval(pr, s, after);
    pr->stats->total_obligations++;
    if (before_iv.lo < 0 || after_iv.lo < 0) {
        diag_push_hint(pr->diags, DIAG_PROOF_FAILED, call->loc, "E_PROOF_TERM",
                       "Recursive call termination metric may be negative", callee->name,
                       "Prove both the current and recursive decreases expressions are nonnegative");
        return false;
    }
    if (!metric_is_strictly_smaller(pr, s, after, caller->decreases)) {
        diag_push_hint(pr->diags, DIAG_PROOF_FAILED, call->loc, "E_PROOF_TERM",
                       "Recursive call termination metric is not proven to decrease", callee->name,
                       "Pass arguments that make the callee's decreases expression strictly smaller");
        return false;
    }
    pr->stats->proven_termination++;
    return true;
}

/* Extract linear form: var_id + offset (var_id == 0 means pure constant) */
static bool as_linear(Prover *pr, DBMState *s, const Expr *e, int *out_var, i128 *out_off) {
    if (e->kind == EXPR_INT) {
        *out_var = 0;
        *out_off = (i128)e->u.int_val;
        return true;
    }
    if (e->kind == EXPR_UNARY && e->u.unary.op == UN_NEG) {
        int v; i128 o;
        if (as_linear(pr, s, e->u.unary.operand, &v, &o) && v == 0) {
            *out_var = 0;
            *out_off = -o;
            return true;
        }
    }
    if (e->kind == EXPR_VAR) {
        int id = vt_find(&pr->vt, e->u.var.name);
        if (id < 0) return false;
        *out_var = id;
        *out_off = 0;
        return true;
    }
    if (e->kind == EXPR_LEN && e->u.len.target->kind == EXPR_VAR) {
        int id = vt_len_var(pr, s, e->u.len.target->u.var.name);
        if (id < 0) return false;
        *out_var = id;
        *out_off = 0;
        return true;
    }
    if (e->kind == EXPR_BINARY && (e->u.binary.op == BIN_ADD || e->u.binary.op == BIN_SUB)) {
        int v1, v2;
        i128 o1, o2;
        if (as_linear(pr, s, e->u.binary.left, &v1, &o1) &&
            as_linear(pr, s, e->u.binary.right, &v2, &o2)) {
            if (e->u.binary.op == BIN_ADD) {
                if (v2 == 0) { *out_var = v1; *out_off = o1 + o2; return true; }
                if (v1 == 0) { *out_var = v2; *out_off = o1 + o2; return true; }
            } else {
                if (v2 == 0) { *out_var = v1; *out_off = o1 - o2; return true; }
            }
        }
    }
    return false;
}

static Interval eval_interval(Prover *pr, const DBMState *s, const Expr *e);

/* Keep abstract arithmetic within a safe range. An unrepresentable bound
   becomes unknown so it can never establish a proof. */
static Interval iv_unknown(void) { return iv_make(-DBM_INF, DBM_INF); }

static Interval iv_type(const Expr *e) {
    if (e->type && e->type->kind == TY_I64) return iv_make(I64_MIN_128, I64_MAX_128);
    if (e->type && e->type->kind == TY_U64) return iv_make(0, U64_MAX_128);
    return iv_unknown();
}

static bool iv_bounded(Interval v) {
    return v.lo > -DBM_INF / 2 && v.hi < DBM_INF / 2;
}

static Interval eval_interval(Prover *pr, const DBMState *s, const Expr *e) {
    if (s->infeasible) return iv_make(1, 0);
    switch (e->kind) {
        case EXPR_INT:
            return iv_make(e->u.int_val, e->u.int_val);
        case EXPR_VAR: {
            int id = vt_find(&pr->vt, e->u.var.name);
            if (id < 0) return iv_type(e);
            return dbm_get_interval(s, id);
        }
        case EXPR_LEN: {
            if (e->u.len.target->kind == EXPR_VAR) {
                size_t l = strlen(e->u.len.target->u.var.name) + 5;
                char buf[128];
                if (l < sizeof(buf)) {
                    snprintf(buf, sizeof(buf), "%s$len", e->u.len.target->u.var.name);
                    int id = vt_find(&pr->vt, buf);
                    if (id >= 0) return dbm_get_interval(s, id);
                }
            }
            return iv_make(0, I64_MAX_128);
        }
        case EXPR_UNARY: {
            Interval iv = eval_interval(pr, s, e->u.unary.operand);
            if (e->u.unary.op == UN_NEG) {
                if (!iv_bounded(iv)) return iv_unknown();
                return iv_make(-iv.hi, -iv.lo);
            }
            return iv;
        }
        case EXPR_BINARY: {
            Interval a = eval_interval(pr, s, e->u.binary.left);
            Interval b = eval_interval(pr, s, e->u.binary.right);
            if (a.lo > a.hi || b.lo > b.hi) return iv_make(1, 0);
            if (!iv_bounded(a) || !iv_bounded(b)) return iv_unknown();
            switch (e->u.binary.op) {
                case BIN_ADD: return iv_make(a.lo + b.lo, a.hi + b.hi);
                case BIN_SUB: {
                    Interval res = iv_make(a.lo - b.hi, a.hi - b.lo);
                    int v1, v2;
                    i128 o1, o2;
                    if (as_linear(pr, (DBMState *)s, e->u.binary.left, &v1, &o1) &&
                        as_linear(pr, (DBMState *)s, e->u.binary.right, &v2, &o2)) {
                        if (s->m[v2][v1] < DBM_INF / 2) {
                            res.lo = i128_max(res.lo, -s->m[v2][v1] + (o1 - o2));
                        }
                        if (s->m[v1][v2] < DBM_INF / 2) {
                            res.hi = i128_min(res.hi, s->m[v1][v2] + (o1 - o2));
                        }
                    }
                    return res;
                }
                case BIN_MUL: {
                    i128 p1, p2, p3, p4;
                    if (__builtin_mul_overflow(a.lo, b.lo, &p1) ||
                        __builtin_mul_overflow(a.lo, b.hi, &p2) ||
                        __builtin_mul_overflow(a.hi, b.lo, &p3) ||
                        __builtin_mul_overflow(a.hi, b.hi, &p4)) return iv_unknown();
                    return iv_make(i128_min(i128_min(p1, p2), i128_min(p3, p4)),
                                   i128_max(i128_max(p1, p2), i128_max(p3, p4)));
                }
                case BIN_DIV:
                case BIN_IDIV: {
                    if (b.lo > 0) {
                        i128 lo = a.lo >= 0 ? a.lo / b.hi : a.lo / b.lo;
                        i128 hi = a.hi >= 0 ? a.hi / b.lo : a.hi / b.hi;
                        return iv_make(lo, hi);
                    }
                    return iv_unknown();
                }
                case BIN_MOD: {
                    if (b.lo > 0 && a.lo >= 0) {
                        return iv_make(0, b.hi - 1);
                    }
                    return iv_unknown();
                }
                default:
                    return iv_unknown();
            }
        }
        default:
            return iv_type(e);
    }
}

static void assume_cond(Prover *pr, DBMState *s, const Expr *cond, bool truth) {
    if (s->infeasible || !cond) return;
    if (cond->kind == EXPR_UNARY && cond->u.unary.op == UN_NOT) {
        assume_cond(pr, s, cond->u.unary.operand, !truth);
        return;
    }
    if (cond->kind == EXPR_BINARY) {
        BinaryOp op = cond->u.binary.op;
        if (op == BIN_AND && truth) {
            assume_cond(pr, s, cond->u.binary.left, true);
            assume_cond(pr, s, cond->u.binary.right, true);
            return;
        }
        if (op == BIN_OR && !truth) {
            assume_cond(pr, s, cond->u.binary.left, false);
            assume_cond(pr, s, cond->u.binary.right, false);
            return;
        }
        if (!truth) {
            switch (op) {
                case BIN_LT: op = BIN_GE; break;
                case BIN_LE: op = BIN_GT; break;
                case BIN_GT: op = BIN_LE; break;
                case BIN_GE: op = BIN_LT; break;
                case BIN_EQ: op = BIN_NE; break;
                case BIN_NE: op = BIN_EQ; break;
                default: return;
            }
        }
        int v1, v2;
        i128 o1, o2;
        if (as_linear(pr, s, cond->u.binary.left, &v1, &o1) &&
            as_linear(pr, s, cond->u.binary.right, &v2, &o2)) {
            /* v1 + o1 <op> v2 + o2  =>  v1 - v2 <op> o2 - o1 */
            i128 d = o2 - o1;
            switch (op) {
                case BIN_LE: dbm_add_constraint(s, v1, v2, d); break;
                case BIN_LT: dbm_add_constraint(s, v1, v2, d - 1); break;
                case BIN_GE: dbm_add_constraint(s, v2, v1, -d); break;
                case BIN_GT: dbm_add_constraint(s, v2, v1, -d - 1); break;
                case BIN_EQ:
                    dbm_add_constraint(s, v1, v2, d);
                    dbm_add_constraint(s, v2, v1, -d);
                    break;
                default: break;
            }
        }
    }
}

/* Check if cond is provably true in state s by testing if assuming !cond makes s infeasible */
static bool check_cond_proven(Prover *pr, const DBMState *s, const Expr *cond) {
    if (s->infeasible) return true;
    if (cond->kind == EXPR_BOOL) return cond->u.bool_val;
    if (cond->kind == EXPR_BINARY && cond->u.binary.op == BIN_AND) {
        return check_cond_proven(pr, s, cond->u.binary.left) &&
               check_cond_proven(pr, s, cond->u.binary.right);
    }
    if (cond->kind == EXPR_BINARY && cond->u.binary.op == BIN_OR) {
        if (check_cond_proven(pr, s, cond->u.binary.left) ||
            check_cond_proven(pr, s, cond->u.binary.right)) return true;
    }
    DBMState *test = malloc(sizeof(*test));
    if (!test) { fprintf(stderr, "Out of memory\n"); exit(1); }
    *test = *s;
    assume_cond(pr, test, cond, false);
    bool proven = test->infeasible;
    free(test);
    if (proven) return true;

    /* Fallback interval check for non-linear conditions */
    if (cond->kind == EXPR_BINARY) {
        Interval l = eval_interval(pr, s, cond->u.binary.left);
        Interval r = eval_interval(pr, s, cond->u.binary.right);
        switch (cond->u.binary.op) {
            case BIN_LT: return l.hi < r.lo;
            case BIN_LE: return l.hi <= r.lo;
            case BIN_GT: return l.lo > r.hi;
            case BIN_GE: return l.lo >= r.hi;
            case BIN_EQ: return l.lo == l.hi && r.lo == r.hi && l.lo == r.lo;
            case BIN_NE: return l.hi < r.lo || r.hi < l.lo;
            default: break;
        }
    }
    return false;
}

static bool prove_expr(Prover *pr, DBMState *s, const Expr *e);

static bool prove_expr(Prover *pr, DBMState *s, const Expr *e) {
    if (s->infeasible || !e) return true;
    switch (e->kind) {
        case EXPR_INT:
        case EXPR_FLOAT:
        case EXPR_BOOL:
        case EXPR_STRING:
        case EXPR_VAR:
            return true;
        case EXPR_FIELD:
            return prove_expr(pr, s, e->u.field.target);
        case EXPR_LEN:
            if (e->u.len.target->kind == EXPR_VAR) {
                int len_id = vt_len_var(pr, s, e->u.len.target->u.var.name);
                if (len_id >= 0 && (s->own[len_id] == OWN_FREED || s->own[len_id] == OWN_MAYBE_FREED)) {
                    diag_push_hint(pr->diags, DIAG_PROOF_FAILED, e->loc, "E_PROOF_UAF",
                                   "Use-after-free in len()", e->u.len.target->u.var.name,
                                   "Move free_slice() after the last use of this slice");
                    return false;
                }
            }
            return prove_expr(pr, s, e->u.len.target);
        case EXPR_UNARY:
            if (!prove_expr(pr, s, e->u.unary.operand)) return false;
            if (e->u.unary.op == UN_NEG && e->type && e->type->kind == TY_I64) {
                Interval iv = eval_interval(pr, s, e->u.unary.operand);
                pr->stats->total_obligations++;
                if (iv.lo <= I64_MIN_128) {
                    diag_push(pr->diags, DIAG_PROOF_FAILED, e->loc, "E_PROOF_OVERFLOW",
                              "Unary negation may overflow INT64_MIN", make_cex(pr, "operand", iv));
                    return false;
                }
                pr->stats->proven_overflow++;
            }
            return true;
        case EXPR_BINARY: {
            if (!prove_expr(pr, s, e->u.binary.left)) return false;
            if (!prove_expr(pr, s, e->u.binary.right)) return false;
            BinaryOp op = e->u.binary.op;
            if (e->type && (e->type->kind == TY_I64 || e->type->kind == TY_U64)) {
                if (op == BIN_ADD || op == BIN_SUB || op == BIN_MUL) {
                    Interval res = eval_interval(pr, s, e);
                    i128 tmin = (e->type->kind == TY_U64) ? 0 : I64_MIN_128;
                    i128 tmax = (e->type->kind == TY_U64) ? U64_MAX_128 : I64_MAX_128;
                    pr->stats->total_obligations++;
                    if (res.lo < tmin || res.hi > tmax) {
                        diag_push(pr->diags, DIAG_PROOF_FAILED, e->loc, "E_PROOF_OVERFLOW",
                                  "Integer arithmetic may overflow", make_cex(pr, "result", res));
                        return false;
                    }
                    pr->stats->proven_overflow++;
                } else if (op == BIN_DIV || op == BIN_IDIV || op == BIN_MOD) {
                    Interval rhs = eval_interval(pr, s, e->u.binary.right);
                    pr->stats->total_obligations++;
                    if (rhs.lo <= 0 && rhs.hi >= 0) {
                        diag_push(pr->diags, DIAG_PROOF_FAILED, e->loc, "E_PROOF_DIVZERO",
                                  "Possible division or modulo by zero", make_cex(pr, "divisor", rhs));
                        return false;
                    }
                    if (e->type->kind == TY_I64 && rhs.lo <= -1 && rhs.hi >= -1) {
                        Interval lhs = eval_interval(pr, s, e->u.binary.left);
                        if (lhs.lo <= I64_MIN_128 && lhs.hi >= I64_MIN_128) {
                            diag_push(pr->diags, DIAG_PROOF_FAILED, e->loc, "E_PROOF_OVERFLOW",
                                      "Division or modulo may overflow INT64_MIN / -1", NULL);
                            return false;
                        }
                    }
                    pr->stats->proven_divzero++;
                }
            }
            return true;
        }
        case EXPR_INDEX: {
            if (!prove_expr(pr, s, e->u.index.target)) return false;
            if (!prove_expr(pr, s, e->u.index.index)) return false;
            if (e->u.index.target->kind != EXPR_VAR) {
                diag_push(pr->diags, DIAG_PROOF_FAILED, e->loc, "E_PROOF_BOUNDS",
                          "Slice indexing target must be a variable for static bounds proof", NULL);
                return false;
            }
            int len_id = vt_len_var(pr, s, e->u.index.target->u.var.name);
            if (len_id >= 0 && (s->own[len_id] == OWN_FREED || s->own[len_id] == OWN_MAYBE_FREED)) {
                diag_push_hint(pr->diags, DIAG_PROOF_FAILED, e->loc, "E_PROOF_UAF",
                               "Use-after-free on slice index", e->u.index.target->u.var.name,
                               "Do not index a slice after calling free_slice() on it");
                return false;
            }
            int idx_v;
            i128 idx_off;
            pr->stats->total_obligations++;
            bool ok = false;
            if (as_linear(pr, s, e->u.index.index, &idx_v, &idx_off)) {
                /* Check 0 <= idx_v + idx_off  and  idx_v + idx_off <= len_id - 1 */
                DBMState *test = malloc(sizeof(*test));
                if (!test) { fprintf(stderr, "Out of memory\n"); exit(1); }
                *test = *s;
                dbm_add_constraint(test, idx_v, 0, -idx_off - 1); /* idx < 0 */
                bool nonnegative = test->infeasible;
                *test = *s;
                dbm_add_constraint(test, len_id, idx_v, idx_off); /* idx >= len */
                ok = nonnegative && test->infeasible;
                free(test);
            } else {
                Interval iiv = eval_interval(pr, s, e->u.index.index);
                Interval liv = dbm_get_interval(s, len_id);
                if (iiv.lo >= 0 && iiv.hi < liv.lo) ok = true;
            }
            if (!ok) {
                Interval iiv = eval_interval(pr, s, e->u.index.index);
                diag_push(pr->diags, DIAG_PROOF_FAILED, e->loc, "E_PROOF_BOUNDS",
                          "Cannot prove slice index is within [0, len(slice))",
                          make_cex(pr, "index", iiv));
                return false;
            }
            pr->stats->proven_bounds++;
            return true;
        }
        case EXPR_CALL: {
            for (int i = 0; i < e->u.call.arg_count; i++) {
                if (!prove_expr(pr, s, e->u.call.args[i])) return false;
            }
            if (strcmp(e->u.call.name, "alloc_i64") == 0 || strcmp(e->u.call.name, "alloc_f64") == 0) {
                Interval nv = eval_interval(pr, s, e->u.call.args[0]);
                pr->stats->total_obligations++;
                if (nv.lo < 0) {
                    diag_push(pr->diags, DIAG_PROOF_FAILED, e->loc, "E_PROOF_ALLOC",
                              "Allocation length must be proven >= 0", make_cex(pr, "len", nv));
                    return false;
                }
                pr->stats->proven_contracts++;
                return true;
            }
            if (strcmp(e->u.call.name, "free_slice") == 0) {
                if (e->u.call.arg_count == 1 && e->u.call.args[0]->kind == EXPR_VAR) {
                    const char *vname = e->u.call.args[0]->u.var.name;
                    int len_id = vt_len_var(pr, s, vname);
                    pr->stats->total_obligations++;
                    if (len_id < 0 || s->own[len_id] == OWN_FREED) {
                        diag_push_hint(pr->diags, DIAG_PROOF_FAILED, e->loc, "E_PROOF_DOUBLE_FREE",
                                       "Double free detected on slice", vname,
                                       "Call free_slice() at most once per allocated slice");
                        return false;
                    }
                    if (s->own[len_id] == OWN_MAYBE_FREED) {
                        diag_push_hint(pr->diags, DIAG_PROOF_FAILED, e->loc, "E_PROOF_DOUBLE_FREE",
                                       "Slice may already have been freed on another branch", vname,
                                       "Ensure free_slice() is called on all branches or once after the branch");
                        return false;
                    }
                    if (s->own[len_id] != OWN_ALIVE) {
                        diag_push_hint(pr->diags, DIAG_PROOF_FAILED, e->loc, "E_PROOF_FREE_BORROWED",
                                       "Cannot free a borrowed slice parameter", vname,
                                       "Only slices created with alloc_i64/alloc_f64 can be freed");
                        return false;
                    }
                    s->own[len_id] = OWN_FREED;
                    pr->stats->proven_ownership++;
                }
                return true;
            }
            FuncDecl *callee = find_func(pr->prog, e->u.call.name);
            if (!callee) return true;
            /* Check slice use-after-free & mut-slice aliasing (soundness of Z_RESTRICT) */
            for (int p = 0; p < callee->param_count; p++) {
                Type *pt = callee->params[p].type;
                if ((pt->kind == TY_SLICE || pt->kind == TY_MUT_SLICE) &&
                    e->u.call.args[p]->kind == EXPR_VAR) {
                    const char *aname = e->u.call.args[p]->u.var.name;
                    int alen = vt_len_var(pr, s, aname);
                    pr->stats->total_obligations++;
                    if (alen >= 0 && (s->own[alen] == OWN_FREED || s->own[alen] == OWN_MAYBE_FREED)) {
                        diag_push_hint(pr->diags, DIAG_PROOF_FAILED, e->u.call.args[p]->loc, "E_PROOF_UAF",
                                       "Passing freed slice to function", aname,
                                       "Move free_slice() after this function call");
                        return false;
                    }
                    if (pt->kind == TY_MUT_SLICE) {
                        for (int q = 0; q < callee->param_count; q++) {
                            if (q == p) continue;
                            Type *qt = callee->params[q].type;
                            if ((qt->kind == TY_SLICE || qt->kind == TY_MUT_SLICE) &&
                                e->u.call.args[q]->kind == EXPR_VAR &&
                                strcmp(aname, e->u.call.args[q]->u.var.name) == 0) {
                                diag_push_hint(pr->diags, DIAG_PROOF_FAILED, e->loc, "E_PROOF_ALIAS",
                                               "Mutable slice aliases another slice argument (violates Z_RESTRICT)", aname,
                                               "Pass distinct non-overlapping slices for mut slice parameters");
                                return false;
                            }
                        }
                    }
                    pr->stats->proven_ownership++;
                }
            }
            if (callee->req_count > 0) {
                for (int r = 0; r < callee->req_count; r++) {
                    pr->stats->total_obligations++;
                    Expr *required = substitute_call_args(pr, callee, e, callee->requires_clauses[r]);
                    bool ok = check_cond_proven(pr, s, required);
                    if (!ok) {
                        diag_push(pr->diags, DIAG_PROOF_FAILED, e->loc, "E_PROOF_PRECOND",
                                  "Call does not satisfy callee 'requires' precondition", callee->name);
                        return false;
                    }
                    pr->stats->proven_contracts++;
                }
            }
            if (is_recursive_call(pr->prog, pr->cur_func, callee) &&
                !prove_recursive_call_termination(pr, s, e, callee)) return false;
            return true;
        }
    }
    return true;
}

static void assume_callee_ensures(Prover *pr, DBMState *s, const Expr *call_e, int res_vid) {
    if (s->infeasible || !call_e || call_e->kind != EXPR_CALL) return;
    FuncDecl *callee = find_func(pr->prog, call_e->u.call.name);
    if (!callee || callee->ens_count == 0) return;

    /* Map result -> res_vid and slice params -> arg len vars */
    for (int e = 0; e < callee->ens_count; e++) {
        const Expr *ens = callee->ensures_clauses[e];
        /* Handle simple binary or AND of binary ensures clauses involving 'result' */
        /* For full generality, bind 'result' to res_vid in vt temporarily */
        VarTable saved_vt = pr->vt;
        /* Alias 'result' name to res_vid by adding or replacing in vt? */
        /* Even cleaner: check if 'result' is in vt; if not, alias in scratch */
        (void)ens;
        pr->vt = saved_vt;
    }
    /* Direct alias approach: temporarily register 'result' and callee param names */
    int r_id = vt_get_or_add(pr, s, "result", callee->ret_type);
    if (r_id > 0) {
        dbm_havoc(s, r_id);
        for (int p = 0; p < callee->param_count; p++) {
            if ((callee->params[p].type->kind == TY_SLICE || callee->params[p].type->kind == TY_MUT_SLICE) &&
                call_e->u.call.args[p]->kind == EXPR_VAR) {
                int alen = vt_len_var(pr, s, call_e->u.call.args[p]->u.var.name);
                int plen = vt_len_var(pr, s, callee->params[p].name);
                if (alen > 0 && plen > 0) {
                    dbm_havoc(s, plen);
                    dbm_add_constraint(s, plen, alen, 0);
                    dbm_add_constraint(s, alen, plen, 0);
                }
            } else if (callee->params[p].type->kind == TY_I64 || callee->params[p].type->kind == TY_U64) {
                Interval aiv = eval_interval(pr, s, call_e->u.call.args[p]);
                int pid = vt_get_or_add(pr, s, callee->params[p].name, callee->params[p].type);
                if (pid > 0) {
                    dbm_havoc(s, pid);
                    dbm_add_constraint(s, 0, pid, -aiv.lo);
                    dbm_add_constraint(s, pid, 0, aiv.hi);
                }
            }
        }
        for (int e = 0; e < callee->ens_count; e++) {
            assume_cond(pr, s, callee->ensures_clauses[e], true);
        }
        if (res_vid > 0) {
            dbm_havoc(s, res_vid);
            dbm_add_constraint(s, res_vid, r_id, 0);
            dbm_add_constraint(s, r_id, res_vid, 0);
        }
    }
}

static void assign_var(Prover *pr, DBMState *s, int vid, const Expr *rhs) {
    if (s->infeasible || vid <= 0) return;

    /* A constant-minus-variable metric can only be tracked across linear
       updates to its variable. Discard the shadow metric for other writes. */
    if (pr->dec_var > 0 && pr->dec_v1 == 0 && vid == pr->dec_v2) {
        int rv;
        i128 offset;
        if (!as_linear(pr, s, rhs, &rv, &offset)) {
            dbm_havoc(s, pr->dec_var);
            pr->dec_var = -1;
        }
    }

    if (rhs->kind == EXPR_CALL) {
        assume_callee_ensures(pr, s, rhs, vid);
        return;
    }

    /* Special pattern: mid = (lo + hi) // 2  where 0 <= lo <= hi */
    if (rhs->kind == EXPR_BINARY && (rhs->u.binary.op == BIN_IDIV || rhs->u.binary.op == BIN_DIV) &&
        rhs->u.binary.right->kind == EXPR_INT && rhs->u.binary.right->u.int_val == 2 &&
        rhs->u.binary.left->kind == EXPR_BINARY && rhs->u.binary.left->u.binary.op == BIN_ADD) {
        int v1, v2;
        i128 o1, o2;
        if (as_linear(pr, s, rhs->u.binary.left->u.binary.left, &v1, &o1) &&
            as_linear(pr, s, rhs->u.binary.left->u.binary.right, &v2, &o2) &&
            o1 == 0 && o2 == 0 && v1 > 0 && v2 > 0) {
            /* Check if v1 <= v2 and v1 >= 0 */
            Interval i1 = dbm_get_interval(s, v1);
            Interval i2 = dbm_get_interval(s, v2);
            if (i1.lo >= 0 && i2.lo >= 0 && s->m[v1][v2] <= 0) {
                Interval sum_iv = eval_interval(pr, s, rhs);
                bool strict = (s->m[v1][v2] <= -1);
                i128 old_hi_diff = (pr->dec_var > 0 && vid == pr->dec_v1 && s->m[vid][v2] < DBM_INF / 2) ? 0 : 0;
                (void)old_hi_diff;
                if (pr->dec_var > 0) {
                    /* Track change to dec_var = dec_v1 - dec_v2 before overwriting vid */
                    if (vid == pr->dec_v1 && v2 == pr->dec_v1 && strict) {
                        /* hi = (lo + hi) // 2  where lo < hi => hi_new <= hi_old - 1 */
                        for (int i = 0; i < s->nvars; i++) {
                            if (i != pr->dec_var && s->m[pr->dec_var][i] < DBM_INF / 2) s->m[pr->dec_var][i] -= 1;
                            if (i != pr->dec_var && s->m[i][pr->dec_var] < DBM_INF / 2) s->m[i][pr->dec_var] = DBM_INF;
                        }
                    } else if (vid == pr->dec_v2 && v1 == pr->dec_v2) {
                        /* lo = (lo + hi) // 2  where lo <= hi => lo_new >= lo_old */
                    }
                }
                dbm_havoc(s, vid);
                dbm_add_constraint(s, 0, vid, -sum_iv.lo);
                dbm_add_constraint(s, vid, 0, sum_iv.hi);
                dbm_add_constraint(s, v1, vid, 0); /* v1 <= mid */
                dbm_add_constraint(s, vid, v2, strict ? -1 : 0); /* mid < v2 or mid <= v2 */
                dbm_close(s);
                return;
            }
        }
    }

    int rv;
    i128 roff;
    if (as_linear(pr, s, rhs, &rv, &roff)) {
        if (pr->dec_var > 0 && (vid == pr->dec_v1 || vid == pr->dec_v2)) {
            /* Compute upper/lower bound on (new_val - old_val) = (rv + roff) - vid */
            i128 max_delta = (s->m[rv][vid] < DBM_INF / 2) ? (s->m[rv][vid] + roff) : DBM_INF;
            i128 min_delta = (s->m[vid][rv] < DBM_INF / 2) ? (-s->m[vid][rv] + roff) : -DBM_INF;
            if (vid == pr->dec_v1) {
                /* dec_var' = dec_var + delta */
                if (max_delta < DBM_INF / 2) {
                    for (int i = 0; i < s->nvars; i++) {
                        if (i != pr->dec_var && s->m[pr->dec_var][i] < DBM_INF / 2) s->m[pr->dec_var][i] += max_delta;
                    }
                } else {
                    for (int i = 0; i < s->nvars; i++) if (i != pr->dec_var) s->m[pr->dec_var][i] = DBM_INF;
                }
                if (min_delta > -DBM_INF / 2) {
                    for (int i = 0; i < s->nvars; i++) {
                        if (i != pr->dec_var && s->m[i][pr->dec_var] < DBM_INF / 2) s->m[i][pr->dec_var] -= min_delta;
                    }
                } else {
                    for (int i = 0; i < s->nvars; i++) if (i != pr->dec_var) s->m[i][pr->dec_var] = DBM_INF;
                }
            } else {
                /* dec_var' = dec_var - delta */
                if (min_delta > -DBM_INF / 2) {
                    for (int i = 0; i < s->nvars; i++) {
                        if (i != pr->dec_var && s->m[pr->dec_var][i] < DBM_INF / 2) s->m[pr->dec_var][i] -= min_delta;
                    }
                } else {
                    for (int i = 0; i < s->nvars; i++) if (i != pr->dec_var) s->m[pr->dec_var][i] = DBM_INF;
                }
                if (max_delta < DBM_INF / 2) {
                    for (int i = 0; i < s->nvars; i++) {
                        if (i != pr->dec_var && s->m[i][pr->dec_var] < DBM_INF / 2) s->m[i][pr->dec_var] += max_delta;
                    }
                } else {
                    for (int i = 0; i < s->nvars; i++) if (i != pr->dec_var) s->m[i][pr->dec_var] = DBM_INF;
                }
            }
        }
        if (rv == vid) {
            /* Self-update: x = x + roff */
            for (int i = 0; i < s->nvars; i++) {
                if (i != vid) {
                    if (s->m[vid][i] < DBM_INF / 2) s->m[vid][i] += roff;
                    if (s->m[i][vid] < DBM_INF / 2) s->m[i][vid] -= roff;
                }
            }
            dbm_close(s);
            return;
        }
        Interval rhs_iv = eval_interval(pr, s, rhs);
        dbm_havoc(s, vid);
        dbm_add_constraint(s, vid, rv, roff);
        dbm_add_constraint(s, rv, vid, -roff);
        dbm_add_constraint(s, 0, vid, -rhs_iv.lo);
        dbm_add_constraint(s, vid, 0, rhs_iv.hi);
        return;
    }

    Interval rhs_iv = eval_interval(pr, s, rhs);
    dbm_havoc(s, vid);
    if (rhs_iv.lo <= rhs_iv.hi) {
        dbm_add_constraint(s, 0, vid, -rhs_iv.lo);
        dbm_add_constraint(s, vid, 0, rhs_iv.hi);
    }
}

static void collect_modified_vars(Prover *pr, Stmt **stmts, int count, bool *mod) {
    for (int i = 0; i < count; i++) {
        Stmt *st = stmts[i];
        switch (st->kind) {
            case STMT_LET: {
                int id = vt_find(&pr->vt, st->u.let_s.name);
                if (id > 0) mod[id] = true;
                break;
            }
            case STMT_ASSIGN:
                if (st->u.assign_s.target->kind == EXPR_VAR) {
                    int id = vt_find(&pr->vt, st->u.assign_s.target->u.var.name);
                    if (id > 0) mod[id] = true;
                }
                break;
            case STMT_IF:
                collect_modified_vars(pr, st->u.if_s.then_stmts, st->u.if_s.then_count, mod);
                for (int e = 0; e < st->u.if_s.elif_count; e++) {
                    collect_modified_vars(pr, st->u.if_s.elifs[e].stmts, st->u.if_s.elifs[e].stmt_count, mod);
                }
                collect_modified_vars(pr, st->u.if_s.else_stmts, st->u.if_s.else_count, mod);
                break;
            case STMT_WHILE:
                collect_modified_vars(pr, st->u.while_s.body, st->u.while_s.body_count, mod);
                break;
            case STMT_FOR_RANGE:
                collect_modified_vars(pr, st->u.for_s.body, st->u.for_s.body_count, mod);
                break;
            default:
                break;
        }
    }
}

static bool prove_block(Prover *pr, DBMState *s, Stmt **stmts, int count);

/* Keep large DBM snapshots off the C stack, including for nested blocks. */
typedef struct {
    DBMState rs, cur_rem, acc_out, then_s, es, base, body_s, before_loop;
} BlockScratch;

static bool prove_block_impl(Prover *pr, DBMState *s, Stmt **stmts, int count, BlockScratch *scratch);

static bool prove_block(Prover *pr, DBMState *s, Stmt **stmts, int count) {
    BlockScratch *scratch = malloc(sizeof(*scratch));
    if (!scratch) { fprintf(stderr, "Out of memory\n"); exit(1); }
    bool ok = prove_block_impl(pr, s, stmts, count, scratch);
    free(scratch);
    return ok;
}

static bool prove_block_impl(Prover *pr, DBMState *s, Stmt **stmts, int count, BlockScratch *scratch) {
    for (int i = 0; i < count; i++) {
        if (s->infeasible) return true;
        Stmt *st = stmts[i];
        switch (st->kind) {
            case STMT_PASS:
                break;
            case STMT_BREAK:
            case STMT_CONTINUE: {
                if (!pr->loop) {
                    diag_push(pr->diags, DIAG_ERROR, st->loc, "E_PROOF_CONTROL",
                              "Loop control outside a loop", NULL);
                    return false;
                }
                DBMState *exit = st->kind == STMT_BREAK ?
                    &pr->loop->breaks : &pr->loop->continues;
                dbm_join(exit, exit, s);
                s->infeasible = true;
                break;
            }
            case STMT_ASSERT: {
                if (!prove_expr(pr, s, st->u.assert_s.cond)) return false;
                pr->stats->total_obligations++;
                if (!check_cond_proven(pr, s, st->u.assert_s.cond)) {
                    diag_push(pr->diags, DIAG_PROOF_FAILED, st->loc, "E_PROOF_ASSERT",
                              "Static assertion could not be proven", NULL);
                    return false;
                }
                pr->stats->proven_assertions++;
                assume_cond(pr, s, st->u.assert_s.cond, true);
                break;
            }
            case STMT_LET: {
                if (!prove_expr(pr, s, st->u.let_s.init)) return false;
                Type *vt = st->u.let_s.ann_type;
                if (vt->kind == TY_I64 || vt->kind == TY_U64) {
                    int id = vt_get_or_add(pr, s, st->u.let_s.name, vt);
                    if (id < 0) return false;
                    assign_var(pr, s, id, st->u.let_s.init);
                } else if (vt->kind == TY_MUT_SLICE || vt->kind == TY_SLICE) {
                    int len_id = vt_len_var(pr, s, st->u.let_s.name);
                    if (len_id < 0) return false;
                    if (st->u.let_s.init->kind == EXPR_CALL &&
                        (strcmp(st->u.let_s.init->u.call.name, "alloc_i64") == 0 ||
                         strcmp(st->u.let_s.init->u.call.name, "alloc_f64") == 0)) {
                        assign_var(pr, s, len_id, st->u.let_s.init->u.call.args[0]);
                        s->own[len_id] = OWN_ALIVE;
                    } else {
                        s->own[len_id] = OWN_BORROWED;
                    }
                }
                break;
            }
            case STMT_ASSIGN: {
                if (!prove_expr(pr, s, st->u.assign_s.value)) return false;
                if (!prove_expr(pr, s, st->u.assign_s.target)) return false;
                Expr synth = {0};
                const Expr *value = st->u.assign_s.value;
                if (st->u.assign_s.compound_op != 0) {
                    synth.kind = EXPR_BINARY;
                    synth.loc = st->loc;
                    synth.type = st->u.assign_s.target->type;
                    synth.u.binary.op = (BinaryOp)st->u.assign_s.compound_op;
                    synth.u.binary.left = st->u.assign_s.target;
                    synth.u.binary.right = st->u.assign_s.value;
                    if (!prove_expr(pr, s, &synth)) return false;
                    value = &synth;
                }
                if (st->u.assign_s.target->kind == EXPR_VAR) {
                    int id = vt_find(&pr->vt, st->u.assign_s.target->u.var.name);
                    if (id > 0) assign_var(pr, s, id, value);
                }
                break;
            }
            case STMT_EXPR:
                if (!prove_expr(pr, s, st->u.expr_s.expr)) return false;
                break;
            case STMT_RETURN: {
                if (st->u.return_s.value) {
                    if (!prove_expr(pr, s, st->u.return_s.value)) return false;
                    if (pr->cur_func->ens_count > 0) {
                        scratch->rs = *s;
                        VarTable saved_vt = pr->vt;
                        if (pr->cur_func->ret_type->kind == TY_I64 || pr->cur_func->ret_type->kind == TY_U64) {
                            int rid = vt_get_or_add(pr, &scratch->rs, "result", pr->cur_func->ret_type);
                            if (rid > 0) assign_var(pr, &scratch->rs, rid, st->u.return_s.value);
                        }
                        for (int e = 0; e < pr->cur_func->ens_count; e++) {
                            pr->stats->total_obligations++;
                            if (!check_cond_proven(pr, &scratch->rs, pr->cur_func->ensures_clauses[e])) {
                                pr->vt = saved_vt;
                                diag_push_hint(pr->diags, DIAG_PROOF_FAILED, st->loc, "E_PROOF_POSTCOND",
                                               "Return value does not satisfy 'ensures' postcondition", NULL,
                                               "Strengthen function logic or precondition to guarantee the postcondition");
                                return false;
                            }
                            pr->stats->proven_contracts++;
                        }
                        pr->vt = saved_vt;
                    }
                }
                /* Check no owned slices are leaked on return */
                for (int v = 1; v < pr->vt.count; v++) {
                    if (s->own[v] == OWN_ALIVE || s->own[v] == OWN_MAYBE_FREED) {
                        pr->stats->total_obligations++;
                        diag_push_hint(pr->diags, DIAG_PROOF_FAILED, st->loc, "E_PROOF_LEAK",
                                       "Memory leak: owned slice not freed before return", pr->vt.names[v],
                                       "Call free_slice() on this slice before returning");
                        return false;
                    }
                }
                s->infeasible = true; /* Path terminated by return */
                break;
            }
            case STMT_IF: {
                if (!prove_expr(pr, s, st->u.if_s.cond)) return false;
                scratch->cur_rem = *s;
                dbm_init(&scratch->acc_out, s->nvars);
                scratch->acc_out.infeasible = true;

                /* Then branch */
                scratch->then_s = scratch->cur_rem;
                assume_cond(pr, &scratch->then_s, st->u.if_s.cond, true);
                if (!prove_block(pr, &scratch->then_s, st->u.if_s.then_stmts, st->u.if_s.then_count)) return false;
                dbm_join(&scratch->acc_out, &scratch->acc_out, &scratch->then_s);

                /* Remaining state after negating cond */
                assume_cond(pr, &scratch->cur_rem, st->u.if_s.cond, false);

                /* Elifs */
                for (int e = 0; e < st->u.if_s.elif_count; e++) {
                    if (!prove_expr(pr, &scratch->cur_rem, st->u.if_s.elifs[e].cond)) return false;
                    scratch->es = scratch->cur_rem;
                    assume_cond(pr, &scratch->es, st->u.if_s.elifs[e].cond, true);
                    if (!prove_block(pr, &scratch->es, st->u.if_s.elifs[e].stmts, st->u.if_s.elifs[e].stmt_count)) return false;
                    dbm_join(&scratch->acc_out, &scratch->acc_out, &scratch->es);
                    assume_cond(pr, &scratch->cur_rem, st->u.if_s.elifs[e].cond, false);
                }

                /* Else */
                if (st->u.if_s.else_count > 0) {
                    if (!prove_block(pr, &scratch->cur_rem, st->u.if_s.else_stmts, st->u.if_s.else_count)) return false;
                }
                dbm_join(&scratch->acc_out, &scratch->acc_out, &scratch->cur_rem);
                *s = scratch->acc_out;
                break;
            }
            case STMT_FOR_RANGE: {
                if (!prove_expr(pr, s, st->u.for_s.start)) return false;
                if (!prove_expr(pr, s, st->u.for_s.end)) return false;

                static Type ty_i64_l = {TY_I64, NULL, NULL, NULL};
                int ivar = vt_get_or_add(pr, s, st->u.for_s.var_name, &ty_i64_l);
                if (ivar < 0) return false;

                /* Base case: invariants hold when i = start (if loop executes at least once: start < end) */
                scratch->base = *s;
                assign_var(pr, &scratch->base, ivar, st->u.for_s.start);
                assume_cond(pr, &scratch->base, st->u.for_s.end, true); /* no-op if not bool, just check start < end */
                {
                    int ev; i128 eoff;
                    if (as_linear(pr, &scratch->base, st->u.for_s.end, &ev, &eoff)) {
                        dbm_add_constraint(&scratch->base, ivar, ev, eoff - 1);
                    }
                }
                for (int k = 0; k < st->u.for_s.inv_count; k++) {
                    pr->stats->total_obligations++;
                    if (!check_cond_proven(pr, &scratch->base, st->u.for_s.invariants[k])) {
                        diag_push(pr->diags, DIAG_PROOF_FAILED, st->u.for_s.invariants[k]->loc,
                                  "E_PROOF_INV_BASE", "Loop invariant does not hold on entry", NULL);
                        return false;
                    }
                    pr->stats->proven_invariants++;
                }

                /* Inductive step */
                bool mod[MAX_VARS] = {0};
                mod[ivar] = true;
                collect_modified_vars(pr, st->u.for_s.body, st->u.for_s.body_count, mod);
                int bound_id;
                i128 bound_offset;
                if ((as_linear(pr, s, st->u.for_s.start, &bound_id, &bound_offset) &&
                     bound_id > 0 && mod[bound_id]) ||
                    (as_linear(pr, s, st->u.for_s.end, &bound_id, &bound_offset) &&
                     bound_id > 0 && mod[bound_id])) {
                    diag_push(pr->diags, DIAG_PROOF_FAILED, st->loc, "E_PROOF_FOR_BOUND",
                              "Range bounds cannot change during the loop", NULL);
                    return false;
                }

                scratch->body_s = *s;
                for (int v = 1; v < pr->vt.count; v++) {
                    if (mod[v]) dbm_havoc(&scratch->body_s, v);
                }
                /* Assume start <= i < end */
                int sv, ev; i128 soff, eoff;
                if (as_linear(pr, &scratch->body_s, st->u.for_s.start, &sv, &soff)) {
                    dbm_add_constraint(&scratch->body_s, sv, ivar, -soff);
                }
                if (as_linear(pr, &scratch->body_s, st->u.for_s.end, &ev, &eoff)) {
                    dbm_add_constraint(&scratch->body_s, ivar, ev, eoff - 1);
                }
                for (int k = 0; k < st->u.for_s.inv_count; k++) {
                    assume_cond(pr, &scratch->body_s, st->u.for_s.invariants[k], true);
                }
                LoopFlow *flow = enter_loop(pr, scratch->body_s.nvars);
                bool body_ok = prove_block(pr, &scratch->body_s, st->u.for_s.body, st->u.for_s.body_count);
                pr->loop = flow->parent;
                if (!body_ok) return false;
                dbm_join(&scratch->body_s, &scratch->body_s, &flow->continues);
                if (!check_loop_ownership(pr, s, &scratch->body_s, &flow->breaks, st->loc)) return false;

                /* Check invariants preserved with i + 1 (if not exited via return) */
                if (!scratch->body_s.infeasible && st->u.for_s.inv_count > 0) {
                    Expr index = {0}, one = {0}, increment = {0};
                    index.kind = EXPR_VAR;
                    index.u.var.name = st->u.for_s.var_name;
                    one.kind = EXPR_INT;
                    one.u.int_val = 1;
                    increment.kind = EXPR_BINARY;
                    increment.u.binary.op = BIN_ADD;
                    increment.u.binary.left = &index;
                    increment.u.binary.right = &one;
                    assign_var(pr, &scratch->body_s, ivar, &increment);
                    for (int k = 0; k < st->u.for_s.inv_count; k++) {
                        pr->stats->total_obligations++;
                        if (!check_cond_proven(pr, &scratch->body_s, st->u.for_s.invariants[k])) {
                            diag_push(pr->diags, DIAG_PROOF_FAILED, st->u.for_s.invariants[k]->loc,
                                      "E_PROOF_INV_STEP", "Loop invariant may not be preserved by loop body", NULL);
                            return false;
                        }
                        pr->stats->proven_invariants++;
                    }
                }

                /* The loop may execute zero times or leave through a break. */
                scratch->before_loop = *s;
                if (pr->dec_var > 0 &&
                    ((pr->dec_v1 > 0 && mod[pr->dec_v1]) ||
                     (pr->dec_v2 > 0 && mod[pr->dec_v2]))) {
                    dbm_havoc(s, pr->dec_var);
                    pr->dec_var = -1;
                }
                for (int v = 1; v < pr->vt.count; v++) {
                    if (mod[v]) dbm_havoc(s, v);
                }
                for (int k = 0; k < st->u.for_s.inv_count; k++) {
                    assume_cond(pr, s, st->u.for_s.invariants[k], true);
                }
                dbm_join(s, s, &scratch->before_loop);
                dbm_join(s, s, &flow->breaks);
                break;
            }
            case STMT_WHILE: {
                for (int k = 0; k < st->u.while_s.inv_count; k++) {
                    if (!prove_expr(pr, s, st->u.while_s.invariants[k])) return false;
                }
                if (!prove_expr(pr, s, st->u.while_s.cond)) return false;

                /* Base case: invariants hold on entry */
                for (int k = 0; k < st->u.while_s.inv_count; k++) {
                    pr->stats->total_obligations++;
                    if (!check_cond_proven(pr, s, st->u.while_s.invariants[k])) {
                        diag_push(pr->diags, DIAG_PROOF_FAILED, st->u.while_s.invariants[k]->loc,
                                  "E_PROOF_INV_BASE", "While loop invariant does not hold on entry", NULL);
                        return false;
                    }
                    pr->stats->proven_invariants++;
                }

                bool mod[MAX_VARS] = {0};
                collect_modified_vars(pr, st->u.while_s.body, st->u.while_s.body_count, mod);

                scratch->body_s = *s;
                for (int v = 1; v < pr->vt.count; v++) {
                    if (mod[v]) dbm_havoc(&scratch->body_s, v);
                }
                for (int k = 0; k < st->u.while_s.inv_count; k++) {
                    assume_cond(pr, &scratch->body_s, st->u.while_s.invariants[k], true);
                }
                for (int k = 0; k < st->u.while_s.inv_count; k++) {
                    if (!prove_expr(pr, &scratch->body_s, st->u.while_s.invariants[k])) return false;
                }
                if (!prove_expr(pr, &scratch->body_s, st->u.while_s.cond)) return false;
                assume_cond(pr, &scratch->body_s, st->u.while_s.cond, true);

                /* Track termination metric before body */
                static Type ty_i64_dec = {TY_I64, NULL, NULL, NULL};
                int dec_before = -1;
                int saved_dv1 = pr->dec_v1, saved_dv2 = pr->dec_v2, saved_dvar = pr->dec_var;
                pr->dec_v1 = -1; pr->dec_v2 = -1; pr->dec_var = -1;
                if (st->u.while_s.decreases) {
                    if (!prove_expr(pr, &scratch->body_s, st->u.while_s.decreases)) return false;
                    Interval div = eval_interval(pr, &scratch->body_s, st->u.while_s.decreases);
                    pr->stats->total_obligations++;
                    if (div.lo < 0) {
                        diag_push(pr->diags, DIAG_PROOF_FAILED, st->u.while_s.decreases->loc,
                                  "E_PROOF_TERM", "Termination metric (decreases) may be negative",
                                  make_cex(pr, "decreases", div));
                        return false;
                    }
                    dec_before = vt_get_or_add(pr, &scratch->body_s, "$dec_before", &ty_i64_dec);
                    if (dec_before > 0) assign_var(pr, &scratch->body_s, dec_before, st->u.while_s.decreases);
                    if (st->u.while_s.decreases->kind == EXPR_BINARY &&
                        st->u.while_s.decreases->u.binary.op == BIN_SUB) {
                        i128 o1, o2;
                        int v1, v2;
                        if (as_linear(pr, &scratch->body_s, st->u.while_s.decreases->u.binary.left, &v1, &o1) &&
                            as_linear(pr, &scratch->body_s, st->u.while_s.decreases->u.binary.right, &v2, &o2) &&
                            v1 >= 0 && v2 > 0 && v1 != v2) {
                            pr->dec_v1 = v1;
                            pr->dec_v2 = v2;
                            pr->dec_var = vt_get_or_add(pr, &scratch->body_s, "$dec_var", &ty_i64_dec);
                            if (pr->dec_var > 0 && dec_before > 0) {
                                dbm_havoc(&scratch->body_s, pr->dec_var);
                                dbm_add_constraint(&scratch->body_s, pr->dec_var, dec_before, 0);
                                dbm_add_constraint(&scratch->body_s, dec_before, pr->dec_var, 0);
                            }
                        }
                    }
                }

                LoopFlow *flow = enter_loop(pr, scratch->body_s.nvars);
                bool body_ok = prove_block(pr, &scratch->body_s, st->u.while_s.body, st->u.while_s.body_count);
                pr->loop = flow->parent;
                if (!body_ok) {
                    pr->dec_v1 = saved_dv1; pr->dec_v2 = saved_dv2; pr->dec_var = saved_dvar;
                    return false;
                }
                dbm_join(&scratch->body_s, &scratch->body_s, &flow->continues);
                if (!check_loop_ownership(pr, s, &scratch->body_s, &flow->breaks, st->loc)) return false;

                if (!st->u.while_s.decreases && !scratch->body_s.infeasible) {
                    pr->dec_v1 = saved_dv1; pr->dec_v2 = saved_dv2; pr->dec_var = saved_dvar;
                    diag_push_hint(pr->diags, DIAG_PROOF_FAILED, st->loc, "E_PROOF_TERM",
                                   "While loop requires a decreases metric", NULL,
                                   "Add a nonnegative integer decreases expression that strictly decreases");
                    return false;
                }

                if (!scratch->body_s.infeasible) {
                    if (!prove_expr(pr, &scratch->body_s, st->u.while_s.cond)) {
                        pr->dec_v1 = saved_dv1; pr->dec_v2 = saved_dv2; pr->dec_var = saved_dvar;
                        return false;
                    }
                    for (int k = 0; k < st->u.while_s.inv_count; k++) {
                        if (!prove_expr(pr, &scratch->body_s, st->u.while_s.invariants[k])) {
                            pr->dec_v1 = saved_dv1; pr->dec_v2 = saved_dv2; pr->dec_var = saved_dvar;
                            return false;
                        }
                    }
                    for (int k = 0; k < st->u.while_s.inv_count; k++) {
                        pr->stats->total_obligations++;
                        if (!check_cond_proven(pr, &scratch->body_s, st->u.while_s.invariants[k])) {
                            pr->dec_v1 = saved_dv1; pr->dec_v2 = saved_dv2; pr->dec_var = saved_dvar;
                            diag_push(pr->diags, DIAG_PROOF_FAILED, st->u.while_s.invariants[k]->loc,
                                      "E_PROOF_INV_STEP", "While loop invariant may not be preserved", NULL);
                            return false;
                        }
                        pr->stats->proven_invariants++;
                    }
                    if (st->u.while_s.decreases && dec_before > 0) {
                        bool term_ok = false;
                        if (pr->dec_var > 0 && scratch->body_s.m[pr->dec_var][dec_before] <= -1) {
                            term_ok = true;
                        } else {
                            int dec_after = vt_get_or_add(pr, &scratch->body_s, "$dec_after", &ty_i64_dec);
                            if (dec_after > 0) {
                                assign_var(pr, &scratch->body_s, dec_after, st->u.while_s.decreases);
                                if (scratch->body_s.m[dec_after][dec_before] <= -1) term_ok = true;
                            }
                        }
                        if (!term_ok) {
                            pr->dec_v1 = saved_dv1; pr->dec_v2 = saved_dv2; pr->dec_var = saved_dvar;
                            diag_push(pr->diags, DIAG_PROOF_FAILED, st->u.while_s.decreases->loc,
                                      "E_PROOF_TERM", "Termination metric (decreases) could not be proven to strictly decrease", NULL);
                            return false;
                        }
                        pr->stats->proven_termination++;
                    }
                }
                pr->dec_v1 = saved_dv1; pr->dec_v2 = saved_dv2; pr->dec_var = saved_dvar;

                /* Post-loop state */
                if (pr->dec_var > 0 &&
                    ((pr->dec_v1 > 0 && mod[pr->dec_v1]) ||
                     (pr->dec_v2 > 0 && mod[pr->dec_v2]))) {
                    dbm_havoc(s, pr->dec_var);
                    pr->dec_var = -1;
                }
                for (int v = 1; v < pr->vt.count; v++) {
                    if (mod[v]) dbm_havoc(s, v);
                }
                for (int k = 0; k < st->u.while_s.inv_count; k++) {
                    assume_cond(pr, s, st->u.while_s.invariants[k], true);
                }
                assume_cond(pr, s, st->u.while_s.cond, false);
                dbm_join(s, s, &flow->breaks);
                break;
            }
        }
    }
    return true;
}

bool prove_program(Arena *arena, Program *prog, DiagList *diags, ProofStats *stats) {
    memset(stats, 0, sizeof(*stats));
    for (int i = 0; i < prog->func_count; i++) {
        FuncDecl *fn = prog->funcs[i];
        Prover pr = {arena, prog, diags, stats, fn, {{NULL}, {NULL}, 1}, -1, -1, -1, NULL};
        pr.vt.names[0] = "$ZERO";

        DBMState s;
        dbm_init(&s, 1);

        for (int p = 0; p < fn->param_count; p++) {
            Type *pt = fn->params[p].type;
            if (pt->kind == TY_I64 || pt->kind == TY_U64) {
                vt_get_or_add(&pr, &s, fn->params[p].name, pt);
            } else if (pt->kind == TY_SLICE || pt->kind == TY_MUT_SLICE) {
                int len_id = vt_len_var(&pr, &s, fn->params[p].name);
                if (len_id >= 0) s.own[len_id] = OWN_BORROWED;
            }
        }

        bool requires_ok = true;
        for (int r = 0; r < fn->req_count; r++) {
            if (!prove_expr(&pr, &s, fn->requires_clauses[r])) {
                requires_ok = false;
                break;
            }
            assume_cond(&pr, &s, fn->requires_clauses[r], true);
        }
        if (!requires_ok) continue;

        if (is_recursive_func(prog, fn)) {
            if (!fn->decreases) {
                diag_push_hint(diags, DIAG_PROOF_FAILED, fn->loc, "E_PROOF_TERM",
                               "Recursive function is missing a decreases metric", fn->name,
                               "Add an integer decreases expression over the function parameters");
                continue;
            }
            if (!prove_expr(&pr, &s, fn->decreases)) continue;
            Interval metric = eval_interval(&pr, &s, fn->decreases);
            stats->total_obligations++;
            if (metric.lo < 0) {
                diag_push_hint(diags, DIAG_PROOF_FAILED, fn->decreases->loc, "E_PROOF_TERM",
                               "Recursive function decreases metric may be negative", fn->name,
                               "Add or strengthen a requires clause to prove the decreases metric is nonnegative");
                continue;
            }
            stats->proven_termination++;
        }

        if (!prove_block(&pr, &s, fn->body, fn->body_count)) {
            continue;
        }
        if (!s.infeasible) {
            if (fn->ret_type->kind != TY_VOID) {
                diag_push_hint(diags, DIAG_PROOF_FAILED, fn->loc, "E_PROOF_MISSING_RETURN",
                               "Control may reach end of non-void function without returning", fn->name,
                               "Ensure every control-flow path ends with a return statement");
                continue;
            }
            for (int v = 1; v < pr.vt.count; v++) {
                if (s.own[v] == OWN_ALIVE || s.own[v] == OWN_MAYBE_FREED) {
                    diag_push_hint(diags, DIAG_PROOF_FAILED, fn->loc, "E_PROOF_LEAK",
                                   "Memory leak: owned slice not freed before function exit", pr.vt.names[v],
                                   "Call free_slice() on this slice before function exits");
                    break;
                }
            }
        }
    }
    return !diags->has_error;
}
