#ifndef AXIOM_AST_H
#define AXIOM_AST_H

#include "common.h"

typedef enum {
    TY_VOID = 0,
    TY_I64,
    TY_U64,
    TY_F64,
    TY_BOOL,
    TY_STR,
    TY_SLICE,      /* immutable borrowed slice[T] */
    TY_MUT_SLICE,  /* exclusive mutable mut slice[T] */
    TY_STRUCT
} TypeKind;

typedef struct StructDecl StructDecl;

typedef struct Type {
    TypeKind kind;
    struct Type *elem; /* For TY_SLICE / TY_MUT_SLICE */
    const char *struct_name;
    StructDecl *struct_decl;
} Type;

typedef enum {
    EXPR_INT,
    EXPR_FLOAT,
    EXPR_BOOL,
    EXPR_STRING,
    EXPR_VAR,
    EXPR_UNARY,
    EXPR_BINARY,
    EXPR_CALL,
    EXPR_INDEX,
    EXPR_LEN,
    EXPR_FIELD
} ExprKind;

typedef enum {
    UN_NEG,
    UN_NOT
} UnaryOp;

typedef enum {
    BIN_ADD = 1, BIN_SUB, BIN_MUL, BIN_DIV, BIN_IDIV, BIN_MOD,
    BIN_EQ, BIN_NE, BIN_LT, BIN_LE, BIN_GT, BIN_GE,
    BIN_AND, BIN_OR
} BinaryOp;

typedef struct Expr Expr;
struct Expr {
    ExprKind kind;
    SrcLoc loc;
    Type *type; /* Filled by typechecker */
    union {
        int64_t int_val;
        double float_val;
        bool bool_val;
        const char *str_val;
        struct { const char *name; } var;
        struct { UnaryOp op; Expr *operand; } unary;
        struct { BinaryOp op; Expr *left; Expr *right; } binary;
        struct {
            const char *name;
            Expr **args;
            int arg_count;
        } call;
        struct {
            Expr *target;
            Expr *index;
        } index;
        struct {
            Expr *target;
        } len;
        struct {
            Expr *target;
            const char *field;
        } field;
    } u;
};

typedef enum {
    STMT_LET,       /* var: T = expr  or  var = expr */
    STMT_ASSIGN,    /* var = expr  or  arr[i] = expr  or  var += expr */
    STMT_EXPR,      /* func(...) */
    STMT_RETURN,    /* return expr? */
    STMT_IF,
    STMT_WHILE,
    STMT_FOR_RANGE, /* for i in range(start, end): */
    STMT_ASSERT,    /* assert cond */
    STMT_PASS,
    STMT_BREAK,
    STMT_CONTINUE
} StmtKind;

typedef struct Stmt Stmt;

typedef struct {
    Expr *cond;
    Stmt **stmts;
    int stmt_count;
} ElifBranch;

struct Stmt {
    StmtKind kind;
    SrcLoc loc;
    union {
        struct {
            const char *name;
            Type *ann_type; /* NULL if inferred */
            Expr *init;
            bool is_mut;
        } let_s;
        struct {
            Expr *target; /* EXPR_VAR or EXPR_INDEX */
            Expr *value;
            int compound_op; /* 0 for '=', or BIN_ADD/BIN_SUB/BIN_MUL */
        } assign_s;
        struct {
            Expr *expr;
        } expr_s;
        struct {
            Expr *value; /* NULL for void return */
        } return_s;
        struct {
            Expr *cond;
            Stmt **then_stmts;
            int then_count;
            ElifBranch *elifs;
            int elif_count;
            Stmt **else_stmts;
            int else_count;
        } if_s;
        struct {
            Expr *cond;
            Expr **invariants;
            int inv_count;
            Expr *decreases; /* Optional termination metric */
            Stmt **body;
            int body_count;
        } while_s;
        struct {
            const char *var_name;
            Expr *start; /* defaults to 0 if range(n) */
            Expr *end;
            Expr **invariants;
            int inv_count;
            Stmt **body;
            int body_count;
        } for_s;
        struct {
            Expr *cond;
        } assert_s;
    } u;
};

typedef struct {
    const char *name;
    Type *type;
    SrcLoc loc;
} Param;

typedef struct {
    const char *name;
    SrcLoc loc;
    Param *params;
    int param_count;
    Type *ret_type;
    bool is_pure;
    bool is_inline;
    Expr **requires_clauses;
    int req_count;
    Expr **ensures_clauses;
    int ens_count;
    Expr *decreases; /* Optional termination metric for recursive functions */
    Stmt **body;
    int body_count;
} FuncDecl;

typedef struct {
    const char *name;
    Type *type;
    SrcLoc loc;
} StructField;

struct StructDecl {
    const char *name;
    SrcLoc loc;
    StructField *fields;
    int field_count;
};

typedef struct {
    const char **imports;
    int import_count;
    StructDecl **structs;
    int struct_count;
    FuncDecl **funcs;
    int func_count;
} Program;

#endif
