#include "parser.h"

typedef struct {
    Arena *arena;
    const TokenList *tokens;
    int pos;
    DiagList *diags;
} Parser;

static Token peek(Parser *p) {
    if (p->pos >= p->tokens->count) return p->tokens->items[p->tokens->count - 1];
    return p->tokens->items[p->pos];
}

static Token peek_at(Parser *p, int offset) {
    int idx = p->pos + offset;
    if (idx >= p->tokens->count) return p->tokens->items[p->tokens->count - 1];
    return p->tokens->items[idx];
}

static Token advance(Parser *p) {
    Token t = peek(p);
    if (p->pos < p->tokens->count - 1) p->pos++;
    return t;
}

static bool match(Parser *p, TokenKind k) {
    if (peek(p).kind == k) { advance(p); return true; }
    return false;
}

static bool expect(Parser *p, TokenKind k, const char *msg) {
    if (peek(p).kind == k) { advance(p); return true; }
    diag_push(p->diags, DIAG_ERROR, peek(p).loc, "E_PARSE", msg, NULL);
    return false;
}

static void skip_newlines(Parser *p) {
    while (peek(p).kind == TOK_NEWLINE) advance(p);
}

static Type *make_type(Parser *p, TypeKind k, Type *elem) {
    Type *t = (Type *)arena_alloc(p->arena, sizeof(Type));
    t->kind = k;
    t->elem = elem;
    return t;
}

static Type *parse_type(Parser *p) {
    Token t = peek(p);
    if (match(p, TOK_I64)) return make_type(p, TY_I64, NULL);
    if (match(p, TOK_U64)) return make_type(p, TY_U64, NULL);
    if (match(p, TOK_F64)) return make_type(p, TY_F64, NULL);
    if (match(p, TOK_BOOL)) return make_type(p, TY_BOOL, NULL);
    if (match(p, TOK_STR)) return make_type(p, TY_STR, NULL);
    if (match(p, TOK_VOID)) return make_type(p, TY_VOID, NULL);
    if (match(p, TOK_MUT)) {
        if (!expect(p, TOK_SLICE, "Expected 'slice' after 'mut'")) return NULL;
        if (!expect(p, TOK_LBRACKET, "Expected '[' after 'slice'")) return NULL;
        Type *elem = parse_type(p);
        if (!elem || !expect(p, TOK_RBRACKET, "Expected ']' after slice element type")) return NULL;
        return make_type(p, TY_MUT_SLICE, elem);
    }
    if (match(p, TOK_SLICE)) {
        if (!expect(p, TOK_LBRACKET, "Expected '[' after 'slice'")) return NULL;
        Type *elem = parse_type(p);
        if (!elem || !expect(p, TOK_RBRACKET, "Expected ']' after slice element type")) return NULL;
        return make_type(p, TY_SLICE, elem);
    }
    if (match(p, TOK_IDENT)) {
        Type *st = make_type(p, TY_STRUCT, NULL);
        st->struct_name = t.text;
        return st;
    }
    diag_push(p->diags, DIAG_ERROR, t.loc, "E_PARSE_TYPE", "Expected type annotation", NULL);
    return NULL;
}

static Expr *parse_expr(Parser *p);

static Expr *new_expr(Parser *p, ExprKind k, SrcLoc loc) {
    Expr *e = (Expr *)arena_alloc(p->arena, sizeof(Expr));
    e->kind = k;
    e->loc = loc;
    return e;
}

static Expr *parse_primary(Parser *p) {
    Token t = peek(p);
    if (match(p, TOK_INT)) {
        Expr *e = new_expr(p, EXPR_INT, t.loc);
        e->u.int_val = t.int_val;
        return e;
    }
    if (match(p, TOK_FLOAT)) {
        Expr *e = new_expr(p, EXPR_FLOAT, t.loc);
        e->u.float_val = t.float_val;
        return e;
    }
    if (match(p, TOK_TRUE)) {
        Expr *e = new_expr(p, EXPR_BOOL, t.loc);
        e->u.bool_val = true;
        return e;
    }
    if (match(p, TOK_FALSE)) {
        Expr *e = new_expr(p, EXPR_BOOL, t.loc);
        e->u.bool_val = false;
        return e;
    }
    if (match(p, TOK_STRING)) {
        Expr *e = new_expr(p, EXPR_STRING, t.loc);
        e->u.str_val = t.text;
        return e;
    }
    if (match(p, TOK_LPAREN)) {
        Expr *e = parse_expr(p);
        if (!e || !expect(p, TOK_RPAREN, "Expected ')'")) return NULL;
        return e;
    }
    if (match(p, TOK_IDENT)) {
        if (strcmp(t.text, "len") == 0 && peek(p).kind == TOK_LPAREN) {
            advance(p);
            Expr *arg = parse_expr(p);
            if (!arg || !expect(p, TOK_RPAREN, "Expected ')' after len argument")) return NULL;
            Expr *e = new_expr(p, EXPR_LEN, t.loc);
            e->u.len.target = arg;
            return e;
        }
        if (peek(p).kind == TOK_LPAREN) {
            advance(p);
            Expr **args = NULL;
            int count = 0, cap = 0;
            if (peek(p).kind != TOK_RPAREN) {
                do {
                    Expr *arg = parse_expr(p);
                    if (!arg) return NULL;
                    if (count >= cap) {
                        cap = cap ? cap * 2 : 8;
                        Expr **na = (Expr **)arena_alloc(p->arena, (size_t)cap * sizeof(Expr *));
                        if (args) memcpy(na, args, (size_t)count * sizeof(Expr *));
                        args = na;
                    }
                    args[count++] = arg;
                } while (match(p, TOK_COMMA));
            }
            if (!expect(p, TOK_RPAREN, "Expected ')' after call arguments")) return NULL;
            Expr *e = new_expr(p, EXPR_CALL, t.loc);
            e->u.call.name = t.text;
            e->u.call.args = args;
            e->u.call.arg_count = count;
            return e;
        }
        Expr *e = new_expr(p, EXPR_VAR, t.loc);
        e->u.var.name = t.text;
        return e;
    }
    diag_push(p->diags, DIAG_ERROR, t.loc, "E_PARSE_EXPR", "Expected expression", NULL);
    return NULL;
}

static Expr *parse_postfix(Parser *p) {
    Expr *e = parse_primary(p);
    if (!e) return NULL;
    while (peek(p).kind == TOK_LBRACKET || peek(p).kind == TOK_DOT) {
        if (peek(p).kind == TOK_LBRACKET) {
            Token t = advance(p);
            Expr *idx = parse_expr(p);
            if (!idx || !expect(p, TOK_RBRACKET, "Expected ']'")) return NULL;
            Expr *ix = new_expr(p, EXPR_INDEX, t.loc);
            ix->u.index.target = e;
            ix->u.index.index = idx;
            e = ix;
        } else {
            Token t = advance(p); /* . */
            Token fld = peek(p);
            if (!expect(p, TOK_IDENT, "Expected field name after '.'")) return NULL;
            Expr *fx = new_expr(p, EXPR_FIELD, t.loc);
            fx->u.field.target = e;
            fx->u.field.field = fld.text;
            e = fx;
        }
    }
    return e;
}

static Expr *parse_unary(Parser *p) {
    Token t = peek(p);
    if (match(p, TOK_MINUS)) {
        Expr *op = parse_unary(p);
        if (!op) return NULL;
        Expr *e = new_expr(p, EXPR_UNARY, t.loc);
        e->u.unary.op = UN_NEG;
        e->u.unary.operand = op;
        return e;
    }
    if (match(p, TOK_PLUS)) {
        return parse_unary(p);
    }
    return parse_postfix(p);
}

static Expr *parse_mul(Parser *p) {
    Expr *left = parse_unary(p);
    if (!left) return NULL;
    while (peek(p).kind == TOK_STAR || peek(p).kind == TOK_SLASH ||
           peek(p).kind == TOK_SLASH_SLASH || peek(p).kind == TOK_PERCENT) {
        Token op = advance(p);
        Expr *right = parse_unary(p);
        if (!right) return NULL;
        Expr *e = new_expr(p, EXPR_BINARY, op.loc);
        e->u.binary.op = (op.kind == TOK_STAR) ? BIN_MUL :
                          (op.kind == TOK_SLASH) ? BIN_DIV :
                          (op.kind == TOK_SLASH_SLASH) ? BIN_IDIV : BIN_MOD;
        e->u.binary.left = left;
        e->u.binary.right = right;
        left = e;
    }
    return left;
}

static Expr *parse_add(Parser *p) {
    Expr *left = parse_mul(p);
    if (!left) return NULL;
    while (peek(p).kind == TOK_PLUS || peek(p).kind == TOK_MINUS) {
        Token op = advance(p);
        Expr *right = parse_mul(p);
        if (!right) return NULL;
        Expr *e = new_expr(p, EXPR_BINARY, op.loc);
        e->u.binary.op = (op.kind == TOK_PLUS) ? BIN_ADD : BIN_SUB;
        e->u.binary.left = left;
        e->u.binary.right = right;
        left = e;
    }
    return left;
}

static Expr *parse_cmp(Parser *p) {
    Expr *left = parse_add(p);
    if (!left) return NULL;
    /* Support chained comparisons like 0 <= i < n */
    if (peek(p).kind == TOK_EQ || peek(p).kind == TOK_NE ||
        peek(p).kind == TOK_LT || peek(p).kind == TOK_LE ||
        peek(p).kind == TOK_GT || peek(p).kind == TOK_GE) {
        Expr *chain = NULL;
        while (peek(p).kind == TOK_EQ || peek(p).kind == TOK_NE ||
               peek(p).kind == TOK_LT || peek(p).kind == TOK_LE ||
               peek(p).kind == TOK_GT || peek(p).kind == TOK_GE) {
            Token op = advance(p);
            Expr *right = parse_add(p);
            if (!right) return NULL;
            BinaryOp bop = BIN_EQ;
            switch (op.kind) {
                case TOK_EQ: bop = BIN_EQ; break;
                case TOK_NE: bop = BIN_NE; break;
                case TOK_LT: bop = BIN_LT; break;
                case TOK_LE: bop = BIN_LE; break;
                case TOK_GT: bop = BIN_GT; break;
                case TOK_GE: bop = BIN_GE; break;
                default: break;
            }
            Expr *cmp = new_expr(p, EXPR_BINARY, op.loc);
            cmp->u.binary.op = bop;
            cmp->u.binary.left = left;
            cmp->u.binary.right = right;
            if (!chain) {
                chain = cmp;
            } else {
                Expr *and_e = new_expr(p, EXPR_BINARY, op.loc);
                and_e->u.binary.op = BIN_AND;
                and_e->u.binary.left = chain;
                and_e->u.binary.right = cmp;
                chain = and_e;
            }
            left = right;
        }
        return chain;
    }
    return left;
}

static Expr *parse_not(Parser *p) {
    Token t = peek(p);
    if (match(p, TOK_NOT)) {
        Expr *op = parse_not(p);
        if (!op) return NULL;
        Expr *e = new_expr(p, EXPR_UNARY, t.loc);
        e->u.unary.op = UN_NOT;
        e->u.unary.operand = op;
        return e;
    }
    return parse_cmp(p);
}

static Expr *parse_and(Parser *p) {
    Expr *left = parse_not(p);
    if (!left) return NULL;
    while (peek(p).kind == TOK_AND) {
        Token op = advance(p);
        Expr *right = parse_not(p);
        if (!right) return NULL;
        Expr *e = new_expr(p, EXPR_BINARY, op.loc);
        e->u.binary.op = BIN_AND;
        e->u.binary.left = left;
        e->u.binary.right = right;
        left = e;
    }
    return left;
}

static Expr *parse_or(Parser *p) {
    Expr *left = parse_and(p);
    if (!left) return NULL;
    while (peek(p).kind == TOK_OR) {
        Token op = advance(p);
        Expr *right = parse_and(p);
        if (!right) return NULL;
        Expr *e = new_expr(p, EXPR_BINARY, op.loc);
        e->u.binary.op = BIN_OR;
        e->u.binary.left = left;
        e->u.binary.right = right;
        left = e;
    }
    return left;
}

static Expr *parse_expr(Parser *p) {
    return parse_or(p);
}

static Stmt *new_stmt(Parser *p, StmtKind k, SrcLoc loc) {
    Stmt *s = (Stmt *)arena_alloc(p->arena, sizeof(Stmt));
    s->kind = k;
    s->loc = loc;
    return s;
}

static Stmt *parse_stmt(Parser *p);

static bool parse_block(Parser *p, Stmt ***out_stmts, int *out_count) {
    if (!expect(p, TOK_NEWLINE, "Expected newline before block")) return false;
    if (!expect(p, TOK_INDENT, "Expected indented block")) return false;
    Stmt **stmts = NULL;
    int count = 0, cap = 0;
    while (peek(p).kind != TOK_DEDENT && peek(p).kind != TOK_EOF) {
        skip_newlines(p);
        if (peek(p).kind == TOK_DEDENT || peek(p).kind == TOK_EOF) break;
        Stmt *s = parse_stmt(p);
        if (!s) return false;
        if (count >= cap) {
            cap = cap ? cap * 2 : 16;
            Stmt **ns = (Stmt **)arena_alloc(p->arena, (size_t)cap * sizeof(Stmt *));
            if (stmts) memcpy(ns, stmts, (size_t)count * sizeof(Stmt *));
            stmts = ns;
        }
        stmts[count++] = s;
    }
    if (!expect(p, TOK_DEDENT, "Expected dedent at end of block")) return false;
    *out_stmts = stmts;
    *out_count = count;
    return true;
}

static bool parse_loop_body(Parser *p, Expr ***out_invs, int *out_inv_count, Expr **out_dec, Stmt ***out_stmts, int *out_count) {
    if (!expect(p, TOK_NEWLINE, "Expected newline before loop body")) return false;
    if (!expect(p, TOK_INDENT, "Expected indented loop body")) return false;

    Expr **invs = NULL;
    int inv_count = 0, inv_cap = 0;
    Expr *dec = NULL;
    Stmt **stmts = NULL;
    int count = 0, cap = 0;

    while (peek(p).kind != TOK_DEDENT && peek(p).kind != TOK_EOF) {
        skip_newlines(p);
        if (peek(p).kind == TOK_DEDENT || peek(p).kind == TOK_EOF) break;
        if (match(p, TOK_INVARIANT)) {
            Expr *inv = parse_expr(p);
            if (!inv || !expect(p, TOK_NEWLINE, "Expected newline after invariant")) return false;
            if (inv_count >= inv_cap) {
                inv_cap = inv_cap ? inv_cap * 2 : 8;
                Expr **ni = (Expr **)arena_alloc(p->arena, (size_t)inv_cap * sizeof(Expr *));
                if (invs) memcpy(ni, invs, (size_t)inv_count * sizeof(Expr *));
                invs = ni;
            }
            invs[inv_count++] = inv;
            continue;
        }
        if (match(p, TOK_DECREASES)) {
            dec = parse_expr(p);
            if (!dec || !expect(p, TOK_NEWLINE, "Expected newline after decreases")) return false;
            continue;
        }
        Stmt *s = parse_stmt(p);
        if (!s) return false;
        if (count >= cap) {
            cap = cap ? cap * 2 : 16;
            Stmt **ns = (Stmt **)arena_alloc(p->arena, (size_t)cap * sizeof(Stmt *));
            if (stmts) memcpy(ns, stmts, (size_t)count * sizeof(Stmt *));
            stmts = ns;
        }
        stmts[count++] = s;
    }
    if (!expect(p, TOK_DEDENT, "Expected dedent at end of loop")) return false;
    *out_invs = invs;
    *out_inv_count = inv_count;
    if (out_dec) *out_dec = dec;
    *out_stmts = stmts;
    *out_count = count;
    return true;
}

static Stmt *parse_stmt(Parser *p) {
    Token t = peek(p);

    if (match(p, TOK_PASS)) {
        expect(p, TOK_NEWLINE, "Expected newline after pass");
        return new_stmt(p, STMT_PASS, t.loc);
    }
    if (match(p, TOK_BREAK)) {
        expect(p, TOK_NEWLINE, "Expected newline after break");
        return new_stmt(p, STMT_BREAK, t.loc);
    }
    if (match(p, TOK_CONTINUE)) {
        expect(p, TOK_NEWLINE, "Expected newline after continue");
        return new_stmt(p, STMT_CONTINUE, t.loc);
    }
    if (match(p, TOK_ASSERT)) {
        Expr *c = parse_expr(p);
        if (!c || !expect(p, TOK_NEWLINE, "Expected newline after assert")) return NULL;
        Stmt *s = new_stmt(p, STMT_ASSERT, t.loc);
        s->u.assert_s.cond = c;
        return s;
    }
    if (match(p, TOK_RETURN)) {
        Expr *v = NULL;
        if (peek(p).kind != TOK_NEWLINE && peek(p).kind != TOK_EOF) {
            v = parse_expr(p);
            if (!v) return NULL;
        }
        expect(p, TOK_NEWLINE, "Expected newline after return");
        Stmt *s = new_stmt(p, STMT_RETURN, t.loc);
        s->u.return_s.value = v;
        return s;
    }
    if (match(p, TOK_IF)) {
        Expr *cond = parse_expr(p);
        if (!cond || !expect(p, TOK_COLON, "Expected ':' after if condition")) return NULL;
        Stmt *s = new_stmt(p, STMT_IF, t.loc);
        s->u.if_s.cond = cond;
        if (!parse_block(p, &s->u.if_s.then_stmts, &s->u.if_s.then_count)) return NULL;

        ElifBranch *elifs = NULL;
        int ecount = 0, ecap = 0;
        while (match(p, TOK_ELIF)) {
            Expr *econd = parse_expr(p);
            if (!econd || !expect(p, TOK_COLON, "Expected ':' after elif condition")) return NULL;
            Stmt **estmts = NULL;
            int estmt_count = 0;
            if (!parse_block(p, &estmts, &estmt_count)) return NULL;
            if (ecount >= ecap) {
                ecap = ecap ? ecap * 2 : 4;
                ElifBranch *ne = (ElifBranch *)arena_alloc(p->arena, (size_t)ecap * sizeof(ElifBranch));
                if (elifs) memcpy(ne, elifs, (size_t)ecount * sizeof(ElifBranch));
                elifs = ne;
            }
            elifs[ecount++] = (ElifBranch){econd, estmts, estmt_count};
        }
        s->u.if_s.elifs = elifs;
        s->u.if_s.elif_count = ecount;

        if (match(p, TOK_ELSE)) {
            if (!expect(p, TOK_COLON, "Expected ':' after else")) return NULL;
            if (!parse_block(p, &s->u.if_s.else_stmts, &s->u.if_s.else_count)) return NULL;
        }
        return s;
    }
    if (match(p, TOK_WHILE)) {
        Expr *cond = parse_expr(p);
        if (!cond || !expect(p, TOK_COLON, "Expected ':' after while condition")) return NULL;
        Stmt *s = new_stmt(p, STMT_WHILE, t.loc);
        s->u.while_s.cond = cond;
        if (!parse_loop_body(p, &s->u.while_s.invariants, &s->u.while_s.inv_count,
                             &s->u.while_s.decreases, &s->u.while_s.body, &s->u.while_s.body_count)) {
            return NULL;
        }
        return s;
    }
    if (match(p, TOK_FOR)) {
        Token var = peek(p);
        if (!expect(p, TOK_IDENT, "Expected loop variable name")) return NULL;
        if (!expect(p, TOK_IN, "Expected 'in'")) return NULL;
        if (!expect(p, TOK_RANGE, "Expected 'range'")) return NULL;
        if (!expect(p, TOK_LPAREN, "Expected '(' after range")) return NULL;
        Expr *arg1 = parse_expr(p);
        if (!arg1) return NULL;
        Expr *start = NULL, *end = NULL;
        if (match(p, TOK_COMMA)) {
            start = arg1;
            end = parse_expr(p);
            if (!end) return NULL;
        } else {
            start = new_expr(p, EXPR_INT, t.loc);
            start->u.int_val = 0;
            end = arg1;
        }
        if (!expect(p, TOK_RPAREN, "Expected ')' after range arguments")) return NULL;
        if (!expect(p, TOK_COLON, "Expected ':' after for header")) return NULL;

        Stmt *s = new_stmt(p, STMT_FOR_RANGE, t.loc);
        s->u.for_s.var_name = var.text;
        s->u.for_s.start = start;
        s->u.for_s.end = end;
        if (!parse_loop_body(p, &s->u.for_s.invariants, &s->u.for_s.inv_count,
                             NULL, &s->u.for_s.body, &s->u.for_s.body_count)) {
            return NULL;
        }
        return s;
    }

    /* Typed variable declaration: name: Type = expr */
    if (t.kind == TOK_IDENT && peek_at(p, 1).kind == TOK_COLON) {
        advance(p); /* ident */
        advance(p); /* : */
        Type *ty = parse_type(p);
        if (!ty) return NULL;
        if (!expect(p, TOK_ASSIGN, "Expected '=' in variable declaration")) return NULL;
        Expr *init = parse_expr(p);
        if (!init || !expect(p, TOK_NEWLINE, "Expected newline after declaration")) return NULL;
        Stmt *s = new_stmt(p, STMT_LET, t.loc);
        s->u.let_s.name = t.text;
        s->u.let_s.ann_type = ty;
        s->u.let_s.init = init;
        return s;
    }

    /* Expression or assignment */
    Expr *lhs = parse_expr(p);
    if (!lhs) return NULL;

    if (match(p, TOK_ASSIGN) || match(p, TOK_PLUS_EQ) || match(p, TOK_MINUS_EQ) || match(p, TOK_STAR_EQ)) {
        Token op = p->tokens->items[p->pos - 1];
        Expr *rhs = parse_expr(p);
        if (!rhs || !expect(p, TOK_NEWLINE, "Expected newline after assignment")) return NULL;
        if (lhs->kind != EXPR_VAR && lhs->kind != EXPR_INDEX && lhs->kind != EXPR_FIELD) {
            diag_push(p->diags, DIAG_ERROR, lhs->loc, "E_PARSE_LHS", "Invalid assignment target", NULL);
            return NULL;
        }
        Stmt *s = new_stmt(p, STMT_ASSIGN, t.loc);
        s->u.assign_s.target = lhs;
        s->u.assign_s.value = rhs;
        s->u.assign_s.compound_op = (op.kind == TOK_PLUS_EQ) ? BIN_ADD :
                                    (op.kind == TOK_MINUS_EQ) ? BIN_SUB :
                                    (op.kind == TOK_STAR_EQ) ? BIN_MUL : 0;
        return s;
    }

    if (!expect(p, TOK_NEWLINE, "Expected newline after statement")) return NULL;
    Stmt *s = new_stmt(p, STMT_EXPR, t.loc);
    s->u.expr_s.expr = lhs;
    return s;
}

static FuncDecl *parse_func(Parser *p) {
    bool is_pure = false;
    bool is_inline = false;
    while (match(p, TOK_AT)) {
        Token dec = peek(p);
        if (!expect(p, TOK_IDENT, "Expected decorator name")) return NULL;
        if (strcmp(dec.text, "pure") == 0) is_pure = true;
        else if (strcmp(dec.text, "inline") == 0) is_inline = true;
        else {
            diag_push(p->diags, DIAG_ERROR, dec.loc, "E_PARSE_DEC", "Unknown decorator", NULL);
            return NULL;
        }
        if (!expect(p, TOK_NEWLINE, "Expected newline after decorator")) return NULL;
    }

    Token def_tok = peek(p);
    if (!expect(p, TOK_DEF, "Expected 'def'")) return NULL;
    Token name_tok = peek(p);
    if (!expect(p, TOK_IDENT, "Expected function name")) return NULL;
    if (!expect(p, TOK_LPAREN, "Expected '('")) return NULL;

    Param *params = NULL;
    int pcount = 0, pcap = 0;
    if (peek(p).kind != TOK_RPAREN) {
        do {
            Token pname = peek(p);
            if (!expect(p, TOK_IDENT, "Expected parameter name")) return NULL;
            if (!expect(p, TOK_COLON, "Expected ':' after parameter name")) return NULL;
            Type *ptype = parse_type(p);
            if (!ptype) return NULL;
            if (pcount >= pcap) {
                pcap = pcap ? pcap * 2 : 8;
                Param *np = (Param *)arena_alloc(p->arena, (size_t)pcap * sizeof(Param));
                if (params) memcpy(np, params, (size_t)pcount * sizeof(Param));
                params = np;
            }
            params[pcount++] = (Param){pname.text, ptype, pname.loc};
        } while (match(p, TOK_COMMA));
    }
    if (!expect(p, TOK_RPAREN, "Expected ')'")) return NULL;

    Type *ret_type = make_type(p, TY_VOID, NULL);
    if (match(p, TOK_ARROW)) {
        ret_type = parse_type(p);
        if (!ret_type) return NULL;
    }
    if (!expect(p, TOK_COLON, "Expected ':' before function body")) return NULL;
    if (!expect(p, TOK_NEWLINE, "Expected newline before function body")) return NULL;
    if (!expect(p, TOK_INDENT, "Expected indented function body")) return NULL;

    FuncDecl *fn = (FuncDecl *)arena_alloc(p->arena, sizeof(FuncDecl));
    fn->name = name_tok.text;
    fn->loc = def_tok.loc;
    fn->params = params;
    fn->param_count = pcount;
    fn->ret_type = ret_type;
    fn->is_pure = is_pure;
    fn->is_inline = is_inline;

    int req_cap = 0, ens_cap = 0, body_cap = 0;
    while (peek(p).kind != TOK_DEDENT && peek(p).kind != TOK_EOF) {
        skip_newlines(p);
        if (peek(p).kind == TOK_DEDENT || peek(p).kind == TOK_EOF) break;
        Token decreases_tok = peek(p);
        if (match(p, TOK_DECREASES)) {
            if (fn->decreases) {
                diag_push(p->diags, DIAG_ERROR, decreases_tok.loc, "E_PARSE_DEC", "Function may have only one decreases metric", NULL);
                return NULL;
            }
            fn->decreases = parse_expr(p);
            if (!fn->decreases || !expect(p, TOK_NEWLINE, "Expected newline after decreases")) return NULL;
            continue;
        }
        if (match(p, TOK_REQUIRES)) {
            Expr *req = parse_expr(p);
            if (!req || !expect(p, TOK_NEWLINE, "Expected newline after requires")) return NULL;
            if (fn->req_count >= req_cap) {
                req_cap = req_cap ? req_cap * 2 : 8;
                Expr **nr = (Expr **)arena_alloc(p->arena, (size_t)req_cap * sizeof(Expr *));
                if (fn->requires_clauses) memcpy(nr, fn->requires_clauses, (size_t)fn->req_count * sizeof(Expr *));
                fn->requires_clauses = nr;
            }
            fn->requires_clauses[fn->req_count++] = req;
            continue;
        }
        if (match(p, TOK_ENSURES)) {
            Expr *ens = parse_expr(p);
            if (!ens || !expect(p, TOK_NEWLINE, "Expected newline after ensures")) return NULL;
            if (fn->ens_count >= ens_cap) {
                ens_cap = ens_cap ? ens_cap * 2 : 8;
                Expr **ne = (Expr **)arena_alloc(p->arena, (size_t)ens_cap * sizeof(Expr *));
                if (fn->ensures_clauses) memcpy(ne, fn->ensures_clauses, (size_t)fn->ens_count * sizeof(Expr *));
                fn->ensures_clauses = ne;
            }
            fn->ensures_clauses[fn->ens_count++] = ens;
            continue;
        }
        Stmt *s = parse_stmt(p);
        if (!s) return NULL;
        if (fn->body_count >= body_cap) {
            body_cap = body_cap ? body_cap * 2 : 16;
            Stmt **nb = (Stmt **)arena_alloc(p->arena, (size_t)body_cap * sizeof(Stmt *));
            if (fn->body) memcpy(nb, fn->body, (size_t)fn->body_count * sizeof(Stmt *));
            fn->body = nb;
        }
        fn->body[fn->body_count++] = s;
    }
    if (!expect(p, TOK_DEDENT, "Expected dedent at end of function")) return NULL;
    return fn;
}

static StructDecl *parse_struct(Parser *p) {
    Token st_tok = peek(p);
    if (!expect(p, TOK_STRUCT, "Expected 'struct'")) return NULL;
    Token name_tok = peek(p);
    if (!expect(p, TOK_IDENT, "Expected struct name")) return NULL;
    if (!expect(p, TOK_COLON, "Expected ':' after struct name")) return NULL;
    if (!expect(p, TOK_NEWLINE, "Expected newline after ':'")) return NULL;
    if (!expect(p, TOK_INDENT, "Expected indented struct fields")) return NULL;

    StructField *fields = NULL;
    int fcount = 0, fcap = 0;
    while (peek(p).kind != TOK_DEDENT && peek(p).kind != TOK_EOF) {
        skip_newlines(p);
        if (peek(p).kind == TOK_DEDENT || peek(p).kind == TOK_EOF) break;
        Token fname = peek(p);
        if (!expect(p, TOK_IDENT, "Expected field name")) return NULL;
        if (!expect(p, TOK_COLON, "Expected ':' after field name")) return NULL;
        Type *ftype = parse_type(p);
        if (!ftype || !expect(p, TOK_NEWLINE, "Expected newline after field")) return NULL;
        if (fcount >= fcap) {
            fcap = fcap ? fcap * 2 : 8;
            StructField *nf = (StructField *)arena_alloc(p->arena, (size_t)fcap * sizeof(StructField));
            if (fields) memcpy(nf, fields, (size_t)fcount * sizeof(StructField));
            fields = nf;
        }
        fields[fcount++] = (StructField){fname.text, ftype, fname.loc};
    }
    if (!expect(p, TOK_DEDENT, "Expected dedent at end of struct")) return NULL;
    StructDecl *sd = (StructDecl *)arena_alloc(p->arena, sizeof(StructDecl));
    sd->name = name_tok.text;
    sd->loc = st_tok.loc;
    sd->fields = fields;
    sd->field_count = fcount;
    return sd;
}

Program *parse_program(Arena *arena, const TokenList *tokens, DiagList *diags) {
    Parser p = {arena, tokens, 0, diags};
    Program *prog = (Program *)arena_alloc(arena, sizeof(Program));
    int cap = 0, scap = 0, icap = 0;

    while (peek(&p).kind != TOK_EOF) {
        skip_newlines(&p);
        if (peek(&p).kind == TOK_EOF) break;
        if (match(&p, TOK_IMPORT)) {
            Token path_tok = peek(&p);
            if (!expect(&p, TOK_STRING, "Expected string path after 'import'")) return NULL;
            if (!expect(&p, TOK_NEWLINE, "Expected newline after import")) return NULL;
            if (prog->import_count >= icap) {
                icap = icap ? icap * 2 : 8;
                const char **ni = (const char **)arena_alloc(arena, (size_t)icap * sizeof(const char *));
                if (prog->imports) memcpy(ni, prog->imports, (size_t)prog->import_count * sizeof(const char *));
                prog->imports = ni;
            }
            prog->imports[prog->import_count++] = path_tok.text;
            continue;
        }
        if (peek(&p).kind == TOK_STRUCT) {
            StructDecl *sd = parse_struct(&p);
            if (!sd) return NULL;
            if (prog->struct_count >= scap) {
                scap = scap ? scap * 2 : 8;
                StructDecl **ns = (StructDecl **)arena_alloc(arena, (size_t)scap * sizeof(StructDecl *));
                if (prog->structs) memcpy(ns, prog->structs, (size_t)prog->struct_count * sizeof(StructDecl *));
                prog->structs = ns;
            }
            prog->structs[prog->struct_count++] = sd;
            continue;
        }
        FuncDecl *fn = parse_func(&p);
        if (!fn) return NULL;
        if (prog->func_count >= cap) {
            cap = cap ? cap * 2 : 16;
            FuncDecl **nf = (FuncDecl **)arena_alloc(arena, (size_t)cap * sizeof(FuncDecl *));
            if (prog->funcs) memcpy(nf, prog->funcs, (size_t)prog->func_count * sizeof(FuncDecl *));
            prog->funcs = nf;
        }
        prog->funcs[prog->func_count++] = fn;
    }
    return prog;
}
