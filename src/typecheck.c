#include "types.h"

typedef struct VarSym {
    const char *name;
    Type *type;
    bool is_mut;
    struct VarSym *next;
} VarSym;

typedef struct {
    Arena *arena;
    Program *prog;
    DiagList *diags;
    FuncDecl *cur_func;
    VarSym *scope;
    bool allow_result;
    bool in_contract;
    const Expr *allowed_alloc;
    const Expr *allowed_free;
} TC;

static Type ty_void = {TY_VOID, NULL, NULL, NULL};
static Type ty_i64  = {TY_I64, NULL, NULL, NULL};
static Type ty_f64  = {TY_F64, NULL, NULL, NULL};
static Type ty_bool = {TY_BOOL, NULL, NULL, NULL};
static Type ty_str  = {TY_STR, NULL, NULL, NULL};
static Type ty_mut_slice_i64 = {TY_MUT_SLICE, &ty_i64, NULL, NULL};
static Type ty_mut_slice_f64 = {TY_MUT_SLICE, &ty_f64, NULL, NULL};

bool types_equal(const Type *a, const Type *b) {
    if (!a || !b) return false;
    if (a->kind != b->kind) return false;
    if (a->kind == TY_SLICE || a->kind == TY_MUT_SLICE) {
        return types_equal(a->elem, b->elem);
    }
    if (a->kind == TY_STRUCT) {
        return a->struct_name && b->struct_name && strcmp(a->struct_name, b->struct_name) == 0;
    }
    return true;
}

const char *type_name(const Type *t) {
    if (!t) return "unknown";
    switch (t->kind) {
        case TY_VOID: return "void";
        case TY_I64: return "i64";
        case TY_U64: return "u64";
        case TY_F64: return "f64";
        case TY_BOOL: return "bool";
        case TY_STR: return "str";
        case TY_SLICE: return "slice";
        case TY_MUT_SLICE: return "mut slice";
        case TY_STRUCT: return t->struct_name ? t->struct_name : "struct";
    }
    return "unknown";
}

static bool is_int_type(const Type *t) {
    return t && (t->kind == TY_I64 || t->kind == TY_U64);
}

static bool is_termination_metric(const Expr *expr) {
    if (!expr) return false;
    switch (expr->kind) {
        case EXPR_INT:
        case EXPR_VAR:
            return true;
        case EXPR_UNARY:
            return expr->u.unary.op == UN_NEG && is_termination_metric(expr->u.unary.operand);
        case EXPR_BINARY:
            return expr->u.binary.op <= BIN_MOD &&
                   is_termination_metric(expr->u.binary.left) &&
                   is_termination_metric(expr->u.binary.right);
        case EXPR_LEN:
            return expr->u.len.target && expr->u.len.target->kind == EXPR_VAR;
        default:
            return false;
    }
}

static bool is_num_type(const Type *t) {
    return t && (t->kind == TY_I64 || t->kind == TY_U64 || t->kind == TY_F64);
}

static VarSym *lookup_var(TC *tc, const char *name) {
    for (VarSym *v = tc->scope; v; v = v->next) {
        if (strcmp(v->name, name) == 0) return v;
    }
    return NULL;
}

static void push_var(TC *tc, const char *name, Type *type, bool is_mut) {
    VarSym *v = (VarSym *)arena_alloc(tc->arena, sizeof(VarSym));
    v->name = name;
    v->type = type;
    v->is_mut = is_mut;
    v->next = tc->scope;
    tc->scope = v;
}

static bool is_assignment_target(const Expr *e) {
    if (e->kind == EXPR_VAR) return true;
    if (e->kind == EXPR_INDEX) return e->u.index.target->kind == EXPR_VAR;
    if (e->kind == EXPR_FIELD) return is_assignment_target(e->u.field.target);
    return false;
}

static const Expr *assignment_slice(const Expr *e) {
    if (e->kind == EXPR_INDEX) return e->u.index.target;
    if (e->kind == EXPR_FIELD) return assignment_slice(e->u.field.target);
    return NULL;
}

static StructDecl *lookup_struct(TC *tc, const char *name) {
    for (int i = 0; i < tc->prog->struct_count; i++) {
        if (strcmp(tc->prog->structs[i]->name, name) == 0) return tc->prog->structs[i];
    }
    return NULL;
}

static bool resolve_type(TC *tc, Type *t, SrcLoc loc) {
    if (!t) return false;
    if (t->kind == TY_SLICE || t->kind == TY_MUT_SLICE) return resolve_type(tc, t->elem, loc);
    if (t->kind == TY_STRUCT) {
        StructDecl *sd = lookup_struct(tc, t->struct_name);
        if (!sd) {
            diag_push(tc->diags, DIAG_ERROR, loc, "E_TYPE_UNDEF_STRUCT", "Undefined struct type", t->struct_name);
            return false;
        }
        t->struct_decl = sd;
    }
    return true;
}

static FuncDecl *lookup_func(TC *tc, const char *name) {
    for (int i = 0; i < tc->prog->func_count; i++) {
        if (strcmp(tc->prog->funcs[i]->name, name) == 0) return tc->prog->funcs[i];
    }
    return NULL;
}

static Type *tc_expr(TC *tc, Expr *e);

static Type *tc_expr(TC *tc, Expr *e) {
    switch (e->kind) {
        case EXPR_INT:
            e->type = &ty_i64;
            return e->type;
        case EXPR_FLOAT:
            e->type = &ty_f64;
            return e->type;
        case EXPR_BOOL:
            e->type = &ty_bool;
            return e->type;
        case EXPR_STRING:
            e->type = &ty_str;
            return e->type;
        case EXPR_VAR: {
            if (tc->allow_result && strcmp(e->u.var.name, "result") == 0) {
                e->type = tc->cur_func->ret_type;
                return e->type;
            }
            VarSym *v = lookup_var(tc, e->u.var.name);
            if (!v) {
                diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_UNDEF", "Undefined variable", e->u.var.name);
                return NULL;
            }
            e->type = v->type;
            return e->type;
        }
        case EXPR_UNARY: {
            Type *op = tc_expr(tc, e->u.unary.operand);
            if (!op) return NULL;
            if (e->u.unary.op == UN_NEG) {
                if (op->kind != TY_I64 && op->kind != TY_F64) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_UNARY", "Unary '-' requires i64 or f64", NULL);
                    return NULL;
                }
                e->type = op;
                return op;
            }
            if (e->u.unary.op == UN_NOT) {
                if (op->kind != TY_BOOL) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_UNARY", "'not' requires bool", NULL);
                    return NULL;
                }
                e->type = &ty_bool;
                return &ty_bool;
            }
            return NULL;
        }
        case EXPR_BINARY: {
            Type *lt = tc_expr(tc, e->u.binary.left);
            Type *rt = tc_expr(tc, e->u.binary.right);
            if (!lt || !rt) return NULL;
            BinaryOp op = e->u.binary.op;
            if (op == BIN_AND || op == BIN_OR) {
                if (lt->kind != TY_BOOL || rt->kind != TY_BOOL) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_BIN", "Logical operators require bool operands", NULL);
                    return NULL;
                }
                e->type = &ty_bool;
                return &ty_bool;
            }
            if (!types_equal(lt, rt)) {
                diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_MISMATCH", "Binary operator operands must have identical types", NULL);
                return NULL;
            }
            if (op == BIN_EQ || op == BIN_NE) {
                e->type = &ty_bool;
                return &ty_bool;
            }
            if (op == BIN_LT || op == BIN_LE || op == BIN_GT || op == BIN_GE) {
                if (!is_num_type(lt)) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_BIN", "Ordering comparison requires numeric type", NULL);
                    return NULL;
                }
                e->type = &ty_bool;
                return &ty_bool;
            }
            if (op == BIN_MOD || op == BIN_IDIV) {
                if (!is_int_type(lt)) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_BIN", "Integer division/modulo requires i64 or u64", NULL);
                    return NULL;
                }
                e->type = lt;
                return lt;
            }
            if (!is_num_type(lt)) {
                diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_BIN", "Arithmetic operator requires numeric type", NULL);
                return NULL;
            }
            e->type = lt;
            return lt;
        }
        case EXPR_LEN: {
            if (e->u.len.target->kind != EXPR_VAR) {
                diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_LEN",
                          "len() requires a slice binding", NULL);
                return NULL;
            }
            Type *tt = tc_expr(tc, e->u.len.target);
            if (!tt) return NULL;
            if (tt->kind != TY_SLICE && tt->kind != TY_MUT_SLICE) {
                diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_LEN", "len() requires a slice or mut slice", NULL);
                return NULL;
            }
            e->type = &ty_i64;
            return &ty_i64;
        }
        case EXPR_INDEX: {
            Type *tt = tc_expr(tc, e->u.index.target);
            Type *it = tc_expr(tc, e->u.index.index);
            if (!tt || !it) return NULL;
            if (tt->kind != TY_SLICE && tt->kind != TY_MUT_SLICE) {
                diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_INDEX", "Indexing requires a slice", NULL);
                return NULL;
            }
            if (!is_int_type(it)) {
                diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_INDEX", "Slice index must be i64 or u64", NULL);
                return NULL;
            }
            e->type = tt->elem;
            return e->type;
        }
        case EXPR_FIELD: {
            Type *tt = tc_expr(tc, e->u.field.target);
            if (!tt) return NULL;
            if (tt->kind != TY_STRUCT || !tt->struct_decl) {
                diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_FIELD", "Field access requires a struct value", NULL);
                return NULL;
            }
            StructDecl *sd = tt->struct_decl;
            for (int i = 0; i < sd->field_count; i++) {
                if (strcmp(sd->fields[i].name, e->u.field.field) == 0) {
                    e->type = sd->fields[i].type;
                    return e->type;
                }
            }
            diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_FIELD", "Unknown struct field", e->u.field.field);
            return NULL;
        }
        case EXPR_CALL: {
            const char *name = e->u.call.name;
            if (strcmp(name, "arg_count") == 0 || strcmp(name, "arg_at") == 0) {
                bool count = strcmp(name, "arg_count") == 0;
                if ((tc->cur_func->is_pure || tc->in_contract)) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_PURE", "@pure function cannot access process arguments", NULL);
                    return NULL;
                }
                if (e->u.call.arg_count != (count ? 0 : 1)) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_CALL", "Process argument function has the wrong number of arguments", name);
                    return NULL;
                }
                if (!count) {
                    Type *index = tc_expr(tc, e->u.call.args[0]);
                    if (!index || index->kind != TY_I64) {
                        diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_CALL", "arg_at requires an i64 index", NULL);
                        return NULL;
                    }
                }
                e->type = count ? &ty_i64 : &ty_str;
                return e->type;
            }
            if (strcmp(name, "print") == 0) {
                if ((tc->cur_func->is_pure || tc->in_contract)) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_PURE", "@pure function cannot call print()", NULL);
                    return NULL;
                }
                if (e->u.call.arg_count != 1) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_CALL", "print() takes exactly 1 argument", NULL);
                    return NULL;
                }
                Type *at = tc_expr(tc, e->u.call.args[0]);
                if (!at) return NULL;
                if (at->kind != TY_I64 && at->kind != TY_U64 && at->kind != TY_F64 &&
                    at->kind != TY_BOOL && at->kind != TY_STR) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_CALL",
                              "print() requires a scalar or string", NULL);
                    return NULL;
                }
                e->type = &ty_void;
                return &ty_void;
            }
            if (strcmp(name, "alloc_i64") == 0 || strcmp(name, "alloc_f64") == 0) {
                if (tc->allowed_alloc != e) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_SLICE_ALIAS",
                              "Allocation must initialize a local slice binding", NULL);
                    return NULL;
                }
                if ((tc->cur_func->is_pure || tc->in_contract)) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_PURE", "@pure function cannot allocate", NULL);
                    return NULL;
                }
                if (e->u.call.arg_count != 1) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_CALL", "alloc takes exactly 1 length argument", NULL);
                    return NULL;
                }
                Type *at = tc_expr(tc, e->u.call.args[0]);
                if (!at || at->kind != TY_I64) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_CALL", "alloc length must be i64", NULL);
                    return NULL;
                }
                e->type = (strcmp(name, "alloc_i64") == 0) ? &ty_mut_slice_i64 : &ty_mut_slice_f64;
                return e->type;
            }
            if (strcmp(name, "free_slice") == 0) {
                if (tc->allowed_free != e || e->u.call.arg_count != 1 ||
                    e->u.call.args[0]->kind != EXPR_VAR) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_CALL",
                              "free_slice() requires a standalone call with a slice binding", NULL);
                    return NULL;
                }
                if (tc->cur_func->is_pure || tc->in_contract) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_PURE",
                              "Pure code and contracts cannot free slices", NULL);
                    return NULL;
                }
                if (e->u.call.arg_count != 1) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_CALL", "free_slice takes 1 argument", NULL);
                    return NULL;
                }
                Type *at = tc_expr(tc, e->u.call.args[0]);
                if (!at || at->kind != TY_MUT_SLICE) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_CALL", "free_slice requires mut slice", NULL);
                    return NULL;
                }
                e->type = &ty_void;
                return &ty_void;
            }
            if (strcmp(name, "to_f64") == 0) {
                if (e->u.call.arg_count != 1) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_CALL", "to_f64 takes 1 argument", NULL);
                    return NULL;
                }
                Type *at = tc_expr(tc, e->u.call.args[0]);
                if (!at || !is_int_type(at)) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_CALL", "to_f64 requires integer argument", NULL);
                    return NULL;
                }
                e->type = &ty_f64;
                return &ty_f64;
            }
            if (strcmp(name, "file_rewind") == 0 || strcmp(name, "file_same") == 0) {
                int expected = strcmp(name, "file_same") == 0 ? 2 : 1;
                if ((tc->cur_func->is_pure || tc->in_contract) || e->u.call.arg_count != expected) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_CALL", "Invalid file operation", name);
                    return NULL;
                }
                for (int i = 0; i < expected; i++) {
                    Type *arg = tc_expr(tc, e->u.call.args[i]);
                    if (!arg || arg->kind != TY_I64) {
                        diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_CALL", "Invalid file handle", name);
                        return NULL;
                    }
                }
                e->type = &ty_bool;
                return e->type;
            }
            if (strcmp(name, "file_open_import") == 0 || strcmp(name, "file_open_child") == 0) {
                if ((tc->cur_func->is_pure || tc->in_contract) || e->u.call.arg_count != 4) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_CALL", "Invalid file_open_import call", NULL);
                    return NULL;
                }
                Type *base = tc_expr(tc, e->u.call.args[0]);
                Type *source = tc_expr(tc, e->u.call.args[1]);
                Type *start = tc_expr(tc, e->u.call.args[2]);
                Type *end = tc_expr(tc, e->u.call.args[3]);
                if (!base || base->kind != (strcmp(name, "file_open_child") == 0 ? TY_I64 : TY_STR) || !source ||
                    (source->kind != TY_SLICE && source->kind != TY_MUT_SLICE) ||
                    !source->elem || source->elem->kind != TY_I64 ||
                    !start || start->kind != TY_I64 || !end || end->kind != TY_I64) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_CALL", "Invalid file_open_import arguments", NULL);
                    return NULL;
                }
                e->type = &ty_i64;
                return e->type;
            }
            if (strcmp(name, "file_open_bytes") == 0 || strcmp(name, "file_path") == 0) {
                if ((tc->cur_func->is_pure || tc->in_contract) || e->u.call.arg_count != 2) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_CALL", "Invalid file path operation", name);
                    return NULL;
                }
                Type *first = tc_expr(tc, e->u.call.args[0]);
                Type *second = tc_expr(tc, e->u.call.args[1]);
                bool valid = false;
                if (strcmp(name, "file_open_bytes") == 0) {
                    valid = e->u.call.args[0]->kind == EXPR_VAR && first &&
                            (first->kind == TY_SLICE || first->kind == TY_MUT_SLICE) && first->elem &&
                            first->elem->kind == TY_I64 && second && second->kind == TY_I64;
                } else {
                    valid = first && first->kind == TY_I64 && e->u.call.args[1]->kind == EXPR_VAR &&
                            second && second->kind == TY_MUT_SLICE && second->elem && second->elem->kind == TY_I64;
                }
                if (!valid) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_CALL", "Invalid file path operation arguments", name);
                    return NULL;
                }
                e->type = &ty_i64;
                return e->type;
            }
            if (strcmp(name, "host_compile_c") == 0) {
                if (tc->cur_func->is_pure || tc->in_contract) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_PURE", "@pure function cannot invoke the native compiler", NULL);
                    return NULL;
                }
                if (e->u.call.arg_count != 3) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_CALL", "host_compile_c takes source, output, and compiler paths", NULL);
                    return NULL;
                }
                Type *source = tc_expr(tc, e->u.call.args[0]);
                Type *output = tc_expr(tc, e->u.call.args[1]);
                Type *compiler = tc_expr(tc, e->u.call.args[2]);
                if (!source || source->kind != TY_STR || !output || output->kind != TY_STR ||
                    !compiler || compiler->kind != TY_STR) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_CALL", "host_compile_c requires three string paths", NULL);
                    return NULL;
                }
                e->type = &ty_bool;
                return e->type;
            }
            if (strcmp(name, "file_temp") == 0) {
                if ((tc->cur_func->is_pure || tc->in_contract) || e->u.call.arg_count != 0) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_CALL", "Invalid file_temp call", NULL);
                    return NULL;
                }
                e->type = &ty_i64;
                return e->type;
            }
            if (strcmp(name, "file_open") == 0 || strcmp(name, "file_create") == 0 ||
                strcmp(name, "file_read_byte") == 0 || strcmp(name, "file_write_byte") == 0 ||
                strcmp(name, "file_write_str") == 0 || strcmp(name, "file_close") == 0) {
                if ((tc->cur_func->is_pure || tc->in_contract)) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_PURE", "@pure function cannot perform file I/O", NULL);
                    return NULL;
                }
                int expected_args = strcmp(name, "file_write_byte") == 0 || strcmp(name, "file_write_str") == 0 ? 2 : 1;
                if (e->u.call.arg_count != expected_args) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_CALL", "File I/O function has the wrong number of arguments", name);
                    return NULL;
                }
                Type *arg_type = tc_expr(tc, e->u.call.args[0]);
                bool path_arg = strcmp(name, "file_open") == 0 || strcmp(name, "file_create") == 0;
                bool valid = path_arg ? arg_type && arg_type->kind == TY_STR : arg_type && arg_type->kind == TY_I64;
                if (valid && expected_args == 2) {
                    Type *value_type = tc_expr(tc, e->u.call.args[1]);
                    valid = value_type && (strcmp(name, "file_write_byte") == 0 ? value_type->kind == TY_I64 : value_type->kind == TY_STR);
                }
                if (!valid) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_CALL", "File I/O argument has the wrong type", name);
                    return NULL;
                }
                e->type = strcmp(name, "file_close") == 0 ? &ty_void :
                    (strcmp(name, "file_write_byte") == 0 || strcmp(name, "file_write_str") == 0 ? &ty_bool : &ty_i64);
                return e->type;
            }
            StructDecl *sd = lookup_struct(tc, name);
            if (sd) {
                if (e->u.call.arg_count != sd->field_count) {
                    diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_ARITY", "Struct constructor argument count mismatch", name);
                    return NULL;
                }
                for (int i = 0; i < sd->field_count; i++) {
                    Type *at = tc_expr(tc, e->u.call.args[i]);
                    if (!at || !types_equal(at, sd->fields[i].type)) {
                        diag_push(tc->diags, DIAG_ERROR, e->u.call.args[i]->loc, "E_TYPE_ARG", "Struct field type mismatch", sd->fields[i].name);
                        return NULL;
                    }
                }
                Type *st = (Type *)arena_alloc(tc->arena, sizeof(Type));
                st->kind = TY_STRUCT;
                st->struct_name = sd->name;
                st->struct_decl = sd;
                e->type = st;
                return st;
            }
            FuncDecl *callee = lookup_func(tc, name);
            if (!callee) {
                diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_UNDEF_FN", "Undefined function", name);
                return NULL;
            }
            if ((tc->cur_func->is_pure || tc->in_contract) && !callee->is_pure) {
                diag_push(tc->diags, DIAG_ERROR, e->loc, "E_PURE", "@pure function can only call @pure functions", name);
                return NULL;
            }
            if (e->u.call.arg_count != callee->param_count) {
                diag_push(tc->diags, DIAG_ERROR, e->loc, "E_TYPE_ARITY", "Argument count mismatch", name);
                return NULL;
            }
            for (int i = 0; i < callee->param_count; i++) {
                Type *at = tc_expr(tc, e->u.call.args[i]);
                if (!at) return NULL;
                Type *pt = callee->params[i].type;
                /* Allow mut slice[T] to be passed as immutable slice[T] */
                if (!types_equal(at, pt) &&
                    !(pt->kind == TY_SLICE && at->kind == TY_MUT_SLICE && types_equal(pt->elem, at->elem))) {
                    diag_push(tc->diags, DIAG_ERROR, e->u.call.args[i]->loc, "E_TYPE_ARG", "Argument type mismatch", NULL);
                    return NULL;
                }
            }
            e->type = callee->ret_type;
            return e->type;
        }
    }
    return NULL;
}

static Type *tc_contract_expr(TC *tc, Expr *expr) {
    bool saved = tc->in_contract;
    tc->in_contract = true;
    Type *type = tc_expr(tc, expr);
    tc->in_contract = saved;
    return type;
}

static bool tc_block(TC *tc, Stmt **stmts, int count) {
    VarSym *saved = tc->scope;
    for (int i = 0; i < count; i++) {
        Stmt *s = stmts[i];
        switch (s->kind) {
            case STMT_PASS:
            case STMT_BREAK:
            case STMT_CONTINUE:
                break;
            case STMT_ASSERT: {
                Type *ct = tc_contract_expr(tc, s->u.assert_s.cond);
                if (!ct || ct->kind != TY_BOOL) {
                    diag_push(tc->diags, DIAG_ERROR, s->loc, "E_TYPE_ASSERT", "assert condition must be bool", NULL);
                    return false;
                }
                break;
            }
            case STMT_LET: {
                if (lookup_var(tc, s->u.let_s.name)) {
                    diag_push(tc->diags, DIAG_ERROR, s->loc, "E_TYPE_SHADOW",
                              "Local variable cannot shadow an existing variable", s->u.let_s.name);
                    return false;
                }
                if (s->u.let_s.ann_type && !resolve_type(tc, s->u.let_s.ann_type, s->loc)) return false;
                tc->allowed_alloc = s->u.let_s.init;
                Type *it = tc_expr(tc, s->u.let_s.init);
                tc->allowed_alloc = NULL;
                if (!it) return false;
                if (s->u.let_s.ann_type && !types_equal(s->u.let_s.ann_type, it) &&
                    !(s->u.let_s.ann_type->kind == TY_SLICE && it->kind == TY_MUT_SLICE &&
                      types_equal(s->u.let_s.ann_type->elem, it->elem))) {
                    diag_push(tc->diags, DIAG_ERROR, s->loc, "E_TYPE_LET", "Variable initializer type mismatch", s->u.let_s.name);
                    return false;
                }
                Type *vt = s->u.let_s.ann_type ? s->u.let_s.ann_type : it;
                if (vt->kind == TY_SLICE || vt->kind == TY_MUT_SLICE) {
                    Expr *init = s->u.let_s.init;
                    if (init->kind != EXPR_CALL ||
                        (strcmp(init->u.call.name, "alloc_i64") != 0 &&
                         strcmp(init->u.call.name, "alloc_f64") != 0)) {
                        diag_push(tc->diags, DIAG_ERROR, s->loc, "E_TYPE_SLICE_ALIAS",
                                  "Local slices must be initialized directly by an allocator", NULL);
                        return false;
                    }
                }
                s->u.let_s.ann_type = vt;
                push_var(tc, s->u.let_s.name, vt, true);
                break;
            }
            case STMT_ASSIGN: {
                if (!is_assignment_target(s->u.assign_s.target)) {
                    diag_push(tc->diags, DIAG_ERROR, s->loc, "E_TYPE_ASSIGN",
                              "Assignment requires a variable, slice element, or field", NULL);
                    return false;
                }
                if (s->u.assign_s.target->kind == EXPR_VAR && s->u.assign_s.compound_op == 0) {
                    const char *vname = s->u.assign_s.target->u.var.name;
                    if (!lookup_var(tc, vname)) {
                        /* Python-style implicit local variable declaration */
                        Type *rt = tc_expr(tc, s->u.assign_s.value);
                        if (!rt) return false;
                        s->kind = STMT_LET;
                        Expr *val = s->u.assign_s.value;
                        s->u.let_s.name = vname;
                        s->u.let_s.ann_type = rt;
                        s->u.let_s.init = val;
                        s->u.let_s.is_mut = true;
                        push_var(tc, vname, rt, true);
                        break;
                    }
                }
                if (s->u.assign_s.target->kind == EXPR_VAR) {
                    VarSym *var = lookup_var(tc, s->u.assign_s.target->u.var.name);
                    if (var && !var->is_mut) {
                        diag_push(tc->diags, DIAG_ERROR, s->loc, "E_TYPE_MUT",
                                  "Cannot assign to a loop index", NULL);
                        return false;
                    }
                }
                Type *tt = tc_expr(tc, s->u.assign_s.target);
                Type *vt = tc_expr(tc, s->u.assign_s.value);
                if (!tt || !vt) return false;
                const Expr *arr = assignment_slice(s->u.assign_s.target);
                if (arr) {
                    if (!arr->type || arr->type->kind != TY_MUT_SLICE) {
                        diag_push(tc->diags, DIAG_ERROR, s->loc, "E_TYPE_MUT", "Cannot mutate immutable slice[T]; requires mut slice[T]", NULL);
                        return false;
                    }
                    if ((tc->cur_func->is_pure || tc->in_contract)) {
                        diag_push(tc->diags, DIAG_ERROR, s->loc, "E_PURE", "@pure function cannot mutate slice elements", NULL);
                        return false;
                    }
                }
                if (!types_equal(tt, vt)) {
                    diag_push(tc->diags, DIAG_ERROR, s->loc, "E_TYPE_ASSIGN", "Assignment type mismatch", NULL);
                    return false;
                }
                if (tt->kind == TY_SLICE || tt->kind == TY_MUT_SLICE) {
                    diag_push(tc->diags, DIAG_ERROR, s->loc, "E_TYPE_SLICE_ALIAS",
                              "Slice bindings cannot be reassigned", NULL);
                    return false;
                }
                break;
            }
            case STMT_EXPR:
                tc->allowed_free = s->u.expr_s.expr;
                Type *expr_type = tc_expr(tc, s->u.expr_s.expr);
                tc->allowed_free = NULL;
                if (!expr_type) return false;
                break;
            case STMT_RETURN:
                if (s->u.return_s.value) {
                    Type *rt = tc_expr(tc, s->u.return_s.value);
                    if (!rt) return false;
                    if (!types_equal(rt, tc->cur_func->ret_type)) {
                        diag_push(tc->diags, DIAG_ERROR, s->loc, "E_TYPE_RET", "Return type mismatch", NULL);
                        return false;
                    }
                } else if (tc->cur_func->ret_type->kind != TY_VOID) {
                    diag_push(tc->diags, DIAG_ERROR, s->loc, "E_TYPE_RET", "Non-void function must return a value", NULL);
                    return false;
                }
                break;
            case STMT_IF: {
                Type *ct = tc_expr(tc, s->u.if_s.cond);
                if (!ct || ct->kind != TY_BOOL) {
                    diag_push(tc->diags, DIAG_ERROR, s->loc, "E_TYPE_IF", "if condition must be bool", NULL);
                    return false;
                }
                if (!tc_block(tc, s->u.if_s.then_stmts, s->u.if_s.then_count)) return false;
                for (int e = 0; e < s->u.if_s.elif_count; e++) {
                    Type *ect = tc_expr(tc, s->u.if_s.elifs[e].cond);
                    if (!ect || ect->kind != TY_BOOL) {
                        diag_push(tc->diags, DIAG_ERROR, s->u.if_s.elifs[e].cond->loc, "E_TYPE_IF", "elif condition must be bool", NULL);
                        return false;
                    }
                    if (!tc_block(tc, s->u.if_s.elifs[e].stmts, s->u.if_s.elifs[e].stmt_count)) return false;
                }
                if (s->u.if_s.else_count > 0) {
                    if (!tc_block(tc, s->u.if_s.else_stmts, s->u.if_s.else_count)) return false;
                }
                break;
            }
            case STMT_WHILE: {
                Type *ct = tc_expr(tc, s->u.while_s.cond);
                if (!ct || ct->kind != TY_BOOL) {
                    diag_push(tc->diags, DIAG_ERROR, s->loc, "E_TYPE_WHILE", "while condition must be bool", NULL);
                    return false;
                }
                for (int k = 0; k < s->u.while_s.inv_count; k++) {
                    Type *it = tc_contract_expr(tc, s->u.while_s.invariants[k]);
                    if (!it || it->kind != TY_BOOL) {
                        diag_push(tc->diags, DIAG_ERROR, s->u.while_s.invariants[k]->loc, "E_TYPE_INV", "invariant must be bool", NULL);
                        return false;
                    }
                }
                if (s->u.while_s.decreases) {
                    Type *dt = tc_contract_expr(tc, s->u.while_s.decreases);
                    if (!dt || !is_int_type(dt)) {
                        diag_push(tc->diags, DIAG_ERROR, s->u.while_s.decreases->loc, "E_TYPE_DEC", "decreases metric must be integer", NULL);
                        return false;
                    }
                }
                if (!tc_block(tc, s->u.while_s.body, s->u.while_s.body_count)) return false;
                break;
            }
            case STMT_FOR_RANGE: {
                Type *st = tc_expr(tc, s->u.for_s.start);
                Type *et = tc_expr(tc, s->u.for_s.end);
                if (!st || !et || st->kind != TY_I64 || et->kind != TY_I64) {
                    diag_push(tc->diags, DIAG_ERROR, s->loc, "E_TYPE_FOR", "range() bounds must be i64", NULL);
                    return false;
                }
                VarSym *loop_saved = tc->scope;
                if (lookup_var(tc, s->u.for_s.var_name)) {
                    diag_push(tc->diags, DIAG_ERROR, s->loc, "E_TYPE_SHADOW",
                              "Loop index cannot shadow an existing variable", NULL);
                    return false;
                }
                push_var(tc, s->u.for_s.var_name, &ty_i64, false);
                for (int k = 0; k < s->u.for_s.inv_count; k++) {
                    Type *it = tc_contract_expr(tc, s->u.for_s.invariants[k]);
                    if (!it || it->kind != TY_BOOL) {
                        diag_push(tc->diags, DIAG_ERROR, s->u.for_s.invariants[k]->loc, "E_TYPE_INV", "invariant must be bool", NULL);
                        return false;
                    }
                }
                if (!tc_block(tc, s->u.for_s.body, s->u.for_s.body_count)) return false;
                tc->scope = loop_saved;
                break;
            }
        }
    }
    tc->scope = saved;
    return true;
}

static bool has_struct_cycle(StructDecl *sd, StructDecl **stack, int depth) {
    for (int i = 0; i < depth; i++) {
        if (stack[i] == sd) return true;
    }
    stack[depth] = sd;
    for (int f = 0; f < sd->field_count; f++) {
        Type *ft = sd->fields[f].type;
        if (ft && ft->kind == TY_STRUCT && ft->struct_decl) {
            if (depth + 1 < 64 && has_struct_cycle(ft->struct_decl, stack, depth + 1)) {
                return true;
            }
        }
    }
    return false;
}

bool typecheck_program(Arena *arena, Program *prog, DiagList *diags) {
    TC tc = {arena, prog, diags, NULL, NULL, false, false, NULL, NULL};
    for (int i = 0; i < prog->struct_count; i++) {
        StructDecl *sd = prog->structs[i];
        for (int j = 0; j < i; j++) {
            if (strcmp(sd->name, prog->structs[j]->name) == 0) {
                diag_push(diags, DIAG_ERROR, sd->loc, "E_TYPE_DUPLICATE", "Duplicate struct name", sd->name);
                return false;
            }
        }
        for (int f = 0; f < sd->field_count; f++) {
            TypeKind kind = sd->fields[f].type->kind;
            if (kind == TY_VOID || kind == TY_SLICE || kind == TY_MUT_SLICE) {
                diag_push(diags, DIAG_ERROR, sd->fields[f].loc, "E_TYPE_FIELD",
                          "Struct fields cannot contain void or slices", NULL);
                return false;
            }
            for (int j = 0; j < f; j++) {
                if (strcmp(sd->fields[f].name, sd->fields[j].name) == 0) {
                    diag_push(diags, DIAG_ERROR, sd->fields[f].loc, "E_TYPE_DUPLICATE",
                              "Duplicate struct field", sd->fields[f].name);
                    return false;
                }
            }
            if (!resolve_type(&tc, sd->fields[f].type, sd->fields[f].loc)) return false;
        }
    }
    for (int i = 0; i < prog->struct_count; i++) {
        StructDecl *stack[64];
        if (has_struct_cycle(prog->structs[i], stack, 0)) {
            diag_push_hint(diags, DIAG_ERROR, prog->structs[i]->loc, "E_TYPE_STRUCT_CYCLE",
                           "Recursive value struct has infinite size", prog->structs[i]->name,
                           "Break the cycle using a slice or remove the recursive field");
            return false;
        }
    }
    for (int i = 0; i < prog->func_count; i++) {
        FuncDecl *fn = prog->funcs[i];
        for (int j = 0; j < i; j++) {
            if (strcmp(fn->name, prog->funcs[j]->name) == 0) {
                diag_push(diags, DIAG_ERROR, fn->loc, "E_TYPE_DUPLICATE", "Duplicate function name", fn->name);
                return false;
            }
        }
        if (fn->ret_type->kind == TY_SLICE || fn->ret_type->kind == TY_MUT_SLICE) {
            diag_push(diags, DIAG_ERROR, fn->loc, "E_TYPE_SLICE_ALIAS",
                      "Functions cannot return slices", NULL);
            return false;
        }
        if (strcmp(fn->name, "main") == 0 &&
            (fn->param_count != 0 || (fn->ret_type->kind != TY_I64 && fn->ret_type->kind != TY_VOID))) {
            diag_push(diags, DIAG_ERROR, fn->loc, "E_TYPE_MAIN",
                      "main must take no parameters and return i64 or void", NULL);
            return false;
        }
        tc.cur_func = fn;
        tc.scope = NULL;
        if (!resolve_type(&tc, fn->ret_type, fn->loc)) return false;
        for (int p = 0; p < fn->param_count; p++) {
            if (fn->params[p].type->kind == TY_VOID || lookup_var(&tc, fn->params[p].name)) {
                diag_push(diags, DIAG_ERROR, fn->params[p].loc, "E_TYPE_PARAM",
                          "Parameter must have a value type and a unique name", fn->params[p].name);
                return false;
            }
            if (!resolve_type(&tc, fn->params[p].type, fn->params[p].loc)) return false;
            push_var(&tc, fn->params[p].name, fn->params[p].type, true);
        }
        for (int r = 0; r < fn->req_count; r++) {
            Type *rt = tc_contract_expr(&tc, fn->requires_clauses[r]);
            if (!rt || rt->kind != TY_BOOL) {
                diag_push(diags, DIAG_ERROR, fn->requires_clauses[r]->loc, "E_TYPE_REQ", "requires clause must be bool", NULL);
                return false;
            }
        }
        if (fn->decreases) {
            Type *dt = tc_contract_expr(&tc, fn->decreases);
            if (!dt || !is_int_type(dt) || !is_termination_metric(fn->decreases)) {
                diag_push(diags, DIAG_ERROR, fn->decreases->loc, "E_TYPE_DEC", "Function decreases metric must be an integer expression over parameters", NULL);
                return false;
            }
        }
        tc.allow_result = true;
        for (int e = 0; e < fn->ens_count; e++) {
            Type *et = tc_contract_expr(&tc, fn->ensures_clauses[e]);
            if (!et || et->kind != TY_BOOL) {
                diag_push(diags, DIAG_ERROR, fn->ensures_clauses[e]->loc, "E_TYPE_ENS", "ensures clause must be bool", NULL);
                return false;
            }
        }
        tc.allow_result = false;
        if (!tc_block(&tc, fn->body, fn->body_count)) return false;
    }
    return !diags->has_error;
}
