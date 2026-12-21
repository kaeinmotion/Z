#include "codegen.h"

static void emit_type(FILE *f, const Type *t) {
    if (!t) { fprintf(f, "void"); return; }
    switch (t->kind) {
        case TY_VOID: fprintf(f, "void"); break;
        case TY_I64:  fprintf(f, "int64_t"); break;
        case TY_U64:  fprintf(f, "uint64_t"); break;
        case TY_F64:  fprintf(f, "double"); break;
        case TY_BOOL: fprintf(f, "bool"); break;
        case TY_STR:  fprintf(f, "const char *"); break;
        case TY_SLICE:
        case TY_MUT_SLICE:
            /* Handled specially at decl/param sites */
            fprintf(f, "void *");
            break;
        case TY_STRUCT:
            fprintf(f, "z_struct_%s", t->struct_name);
            break;
    }
}

static void emit_indent(FILE *f, int indent) {
    for (int i = 0; i < indent; i++) fprintf(f, "    ");
}

static void emit_expr(FILE *f, const Expr *e) {
    if (!e) return;
    switch (e->kind) {
        case EXPR_INT:
            fprintf(f, "%lldLL", (long long)e->u.int_val);
            break;
        case EXPR_FLOAT: {
            char value[64];
            snprintf(value, sizeof(value), "%.17g", e->u.float_val);
            fprintf(f, "%s%s", value, strpbrk(value, ".eE") ? "" : ".0");
            break;
        }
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
                fprintf(f, "%s_len", e->u.len.target->u.var.name);
            }
            break;
        case EXPR_INDEX:
            if (e->u.index.target->kind == EXPR_VAR) {
                fprintf(f, "%s_ptr[", e->u.index.target->u.var.name);
                emit_expr(f, e->u.index.index);
                fprintf(f, "]");
            }
            break;
        case EXPR_FIELD:
            emit_expr(f, e->u.field.target);
            fprintf(f, ".%s", e->u.field.field);
            break;
        case EXPR_UNARY:
            fprintf(f, "(");
            fprintf(f, e->u.unary.op == UN_NEG ? "-" : "!");
            emit_expr(f, e->u.unary.operand);
            fprintf(f, ")");
            break;
        case EXPR_BINARY: {
            fprintf(f, "(");
            emit_expr(f, e->u.binary.left);
            const char *op = "+";
            switch (e->u.binary.op) {
                case BIN_ADD: op = " + "; break;
                case BIN_SUB: op = " - "; break;
                case BIN_MUL: op = " * "; break;
                case BIN_DIV:
                case BIN_IDIV: op = " / "; break;
                case BIN_MOD: op = " % "; break;
                case BIN_EQ:  op = " == "; break;
                case BIN_NE:  op = " != "; break;
                case BIN_LT:  op = " < "; break;
                case BIN_LE:  op = " <= "; break;
                case BIN_GT:  op = " > "; break;
                case BIN_GE:  op = " >= "; break;
                case BIN_AND: op = " && "; break;
                case BIN_OR:  op = " || "; break;
            }
            fprintf(f, "%s", op);
            emit_expr(f, e->u.binary.right);
            fprintf(f, ")");
            break;
        }
        case EXPR_CALL: {
            const char *name = e->u.call.name;
            if (strcmp(name, "print") == 0) {
                Type *at = e->u.call.args[0]->type;
                if (at->kind == TY_F64) fprintf(f, "z_print_f64(");
                else if (at->kind == TY_U64) fprintf(f, "z_print_u64(");
                else if (at->kind == TY_BOOL) fprintf(f, "z_print_bool(");
                else if (at->kind == TY_STR) fprintf(f, "z_print_str(");
                else fprintf(f, "z_print_i64(");
                emit_expr(f, e->u.call.args[0]);
                fprintf(f, ")");
                break;
            }
            if (strcmp(name, "to_f64") == 0) {
                fprintf(f, "((double)(");
                emit_expr(f, e->u.call.args[0]);
                fprintf(f, "))");
                break;
            }
            if (strcmp(name, "free_slice") == 0) {
                fprintf(f, "free(%s_ptr)", e->u.call.args[0]->u.var.name);
                break;
            }
            if (strcmp(name, "file_open_bytes") == 0) {
                fprintf(f, "z_file_open_bytes(%s_ptr, %s_len, ", e->u.call.args[0]->u.var.name, e->u.call.args[0]->u.var.name);
                emit_expr(f, e->u.call.args[1]);
                fprintf(f, ")");
                break;
            }
            if (strcmp(name, "file_path") == 0) {
                fprintf(f, "z_file_path(");
                emit_expr(f, e->u.call.args[0]);
                fprintf(f, ", %s_ptr, %s_len)", e->u.call.args[1]->u.var.name, e->u.call.args[1]->u.var.name);
                break;
            }
            if (e->type && e->type->kind == TY_STRUCT &&
                strcmp(name, e->type->struct_name) == 0) {
                fprintf(f, "(z_struct_%s){", e->type->struct_name);
                for (int i = 0; i < e->u.call.arg_count; i++) {
                    if (i > 0) fprintf(f, ", ");
                    emit_expr(f, e->u.call.args[i]);
                }
                fprintf(f, "}");
                break;
            }
            fprintf(f, "z_%s(", name);
            for (int i = 0; i < e->u.call.arg_count; i++) {
                if (i > 0) fprintf(f, ", ");
                Expr *arg = e->u.call.args[i];
                if (arg->type && (arg->type->kind == TY_SLICE || arg->type->kind == TY_MUT_SLICE) &&
                    arg->kind == EXPR_VAR) {
                    fprintf(f, "%s_ptr, %s_len", arg->u.var.name, arg->u.var.name);
                } else {
                    emit_expr(f, arg);
                }
            }
            fprintf(f, ")");
            break;
        }
    }
}

static void emit_stmt(FILE *f, const Stmt *s, int indent);

static void emit_block(FILE *f, Stmt **stmts, int count, int indent) {
    for (int i = 0; i < count; i++) {
        emit_stmt(f, stmts[i], indent);
    }
}

static void emit_stmt(FILE *f, const Stmt *s, int indent) {
    switch (s->kind) {
        case STMT_PASS:
            break;
        case STMT_BREAK:
            emit_indent(f, indent);
            fprintf(f, "break;\n");
            break;
        case STMT_CONTINUE:
            emit_indent(f, indent);
            fprintf(f, "continue;\n");
            break;
        case STMT_ASSERT:
            emit_indent(f, indent);
            fprintf(f, "Z_ASSUME(");
            emit_expr(f, s->u.assert_s.cond);
            fprintf(f, ");\n");
            break;
        case STMT_LET: {
            Type *t = s->u.let_s.ann_type;
            if (t->kind == TY_MUT_SLICE || t->kind == TY_SLICE) {
                emit_indent(f, indent);
                fprintf(f, "int64_t %s_len = ", s->u.let_s.name);
                emit_expr(f, s->u.let_s.init->u.call.args[0]);
                fprintf(f, ";\n");
                emit_indent(f, indent);
                fprintf(f, "Z_ASSUME(%s_len >= 0);\n", s->u.let_s.name);
                emit_indent(f, indent);
                emit_type(f, t->elem);
                fprintf(f, " * Z_RESTRICT %s_ptr = (", s->u.let_s.name);
                emit_type(f, t->elem);
                fprintf(f, " *)Z_ASSUME_ALIGNED(z_alloc_aligned_zero(%s_len, sizeof(", s->u.let_s.name);
                emit_type(f, t->elem);
                fprintf(f, ")), 64);\n");
            } else {
                emit_indent(f, indent);
                emit_type(f, t);
                fprintf(f, " %s = ", s->u.let_s.name);
                emit_expr(f, s->u.let_s.init);
                fprintf(f, ";\n");
            }
            break;
        }
        case STMT_ASSIGN: {
            emit_indent(f, indent);
            emit_expr(f, s->u.assign_s.target);
            const char *op = " = ";
            if (s->u.assign_s.compound_op == BIN_ADD) op = " += ";
            else if (s->u.assign_s.compound_op == BIN_SUB) op = " -= ";
            else if (s->u.assign_s.compound_op == BIN_MUL) op = " *= ";
            fprintf(f, "%s", op);
            emit_expr(f, s->u.assign_s.value);
            fprintf(f, ";\n");
            break;
        }
        case STMT_EXPR:
            emit_indent(f, indent);
            emit_expr(f, s->u.expr_s.expr);
            fprintf(f, ";\n");
            break;
        case STMT_RETURN:
            emit_indent(f, indent);
            if (s->u.return_s.value) {
                fprintf(f, "return ");
                emit_expr(f, s->u.return_s.value);
                fprintf(f, ";\n");
            } else {
                fprintf(f, "return;\n");
            }
            break;
        case STMT_IF:
            emit_indent(f, indent);
            fprintf(f, "if (");
            emit_expr(f, s->u.if_s.cond);
            fprintf(f, ") {\n");
            emit_block(f, s->u.if_s.then_stmts, s->u.if_s.then_count, indent + 1);
            emit_indent(f, indent);
            fprintf(f, "}");
            for (int e = 0; e < s->u.if_s.elif_count; e++) {
                fprintf(f, " else if (");
                emit_expr(f, s->u.if_s.elifs[e].cond);
                fprintf(f, ") {\n");
                emit_block(f, s->u.if_s.elifs[e].stmts, s->u.if_s.elifs[e].stmt_count, indent + 1);
                emit_indent(f, indent);
                fprintf(f, "}");
            }
            if (s->u.if_s.else_count > 0) {
                fprintf(f, " else {\n");
                emit_block(f, s->u.if_s.else_stmts, s->u.if_s.else_count, indent + 1);
                emit_indent(f, indent);
                fprintf(f, "}");
            }
            fprintf(f, "\n");
            break;
        case STMT_WHILE:
            for (int k = 0; k < s->u.while_s.inv_count; k++) {
                emit_indent(f, indent);
                fprintf(f, "Z_ASSUME(");
                emit_expr(f, s->u.while_s.invariants[k]);
                fprintf(f, ");\n");
            }
            emit_indent(f, indent);
            fprintf(f, "while (");
            emit_expr(f, s->u.while_s.cond);
            fprintf(f, ") {\n");
            for (int k = 0; k < s->u.while_s.inv_count; k++) {
                emit_indent(f, indent + 1);
                fprintf(f, "Z_ASSUME(");
                emit_expr(f, s->u.while_s.invariants[k]);
                fprintf(f, ");\n");
            }
            emit_block(f, s->u.while_s.body, s->u.while_s.body_count, indent + 1);
            emit_indent(f, indent);
            fprintf(f, "}\n");
            break;
        case STMT_FOR_RANGE:
            emit_indent(f, indent);
            fprintf(f, "for (int64_t %s = ", s->u.for_s.var_name);
            emit_expr(f, s->u.for_s.start);
            fprintf(f, ", _z_end_%s = ", s->u.for_s.var_name);
            emit_expr(f, s->u.for_s.end);
            fprintf(f, "; %s < _z_end_%s; %s++) {\n", s->u.for_s.var_name, s->u.for_s.var_name, s->u.for_s.var_name);
            emit_block(f, s->u.for_s.body, s->u.for_s.body_count, indent + 1);
            emit_indent(f, indent);
            fprintf(f, "}\n");
            break;
    }
}

static void emit_func_sig(FILE *f, const FuncDecl *fn) {
    if (fn->is_inline) fprintf(f, "Z_INLINE ");
    if (fn->is_pure) fprintf(f, "Z_PURE ");
    emit_type(f, fn->ret_type);
    fprintf(f, " z_%s(", fn->name);
    if (fn->param_count == 0) {
        fprintf(f, "void");
    } else {
        for (int i = 0; i < fn->param_count; i++) {
            if (i > 0) fprintf(f, ", ");
            const Param *p = &fn->params[i];
            if (p->type->kind == TY_SLICE) {
                fprintf(f, "const ");
                emit_type(f, p->type->elem);
                fprintf(f, " * Z_RESTRICT %s_ptr, int64_t %s_len", p->name, p->name);
            } else if (p->type->kind == TY_MUT_SLICE) {
                emit_type(f, p->type->elem);
                fprintf(f, " * Z_RESTRICT %s_ptr, int64_t %s_len", p->name, p->name);
            } else {
                emit_type(f, p->type);
                fprintf(f, " %s", p->name);
            }
        }
    }
    fprintf(f, ")");
}

bool codegen_c(const Program *prog, const char *out_c_path, const char *rt_header_path) {
    FILE *f = fopen(out_c_path, "w");
    if (!f) return false;

    fprintf(f, "/* Generated by z Compiler (zc) - Verified Program */\n");
    fprintf(f, "#include \"%s\"\n\n", rt_header_path);

    /* Struct definitions */
    for (int i = 0; i < prog->struct_count; i++) {
        const StructDecl *sd = prog->structs[i];
        fprintf(f, "typedef struct {\n");
        for (int fld = 0; fld < sd->field_count; fld++) {
            fprintf(f, "    ");
            emit_type(f, sd->fields[fld].type);
            fprintf(f, " %s;\n", sd->fields[fld].name);
        }
        fprintf(f, "} z_struct_%s;\n\n", sd->name);
    }

    /* Forward declarations */
    for (int i = 0; i < prog->func_count; i++) {
        emit_func_sig(f, prog->funcs[i]);
        fprintf(f, ";\n");
    }
    fprintf(f, "\n");

    const FuncDecl *main_fn = NULL;
    for (int i = 0; i < prog->func_count; i++) {
        const FuncDecl *fn = prog->funcs[i];
        if (strcmp(fn->name, "main") == 0) main_fn = fn;
        emit_func_sig(f, fn);
        fprintf(f, " {\n");
        for (int p = 0; p < fn->param_count; p++) {
            const Param *pm = &fn->params[p];
            if (pm->type->kind == TY_SLICE || pm->type->kind == TY_MUT_SLICE) {
                emit_indent(f, 1);
                fprintf(f, "Z_ASSUME(%s_len >= 0);\n", pm->name);
            }
        }
        for (int r = 0; r < fn->req_count; r++) {
            emit_indent(f, 1);
            fprintf(f, "Z_ASSUME(");
            emit_expr(f, fn->requires_clauses[r]);
            fprintf(f, ");\n");
        }
        emit_block(f, fn->body, fn->body_count, 1);
        fprintf(f, "}\n\n");
    }

    if (main_fn) {
        fprintf(f, "int main(int argc, char **argv) {\n    z_set_args(argc, argv);\n");
        if (main_fn->ret_type->kind == TY_VOID) {
            fprintf(f, "    z_main();\n    return 0;\n");
        } else {
            fprintf(f, "    return (int)z_main();\n");
        }
        fprintf(f, "}\n");
    }

    bool ok = !ferror(f);
    if (fclose(f) != 0) ok = false;
    return ok;
}
