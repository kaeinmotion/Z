#include "common.h"
#include <unistd.h>
#include "lexer.h"
#include "parser.h"
#include "types.h"
#include "prover.h"
#include "codegen.h"
#include "smt2.h"

static char *read_entire_file(const char *path) {
    FILE *f = fopen(path, "rb");
    if (!f) return NULL;
    fseek(f, 0, SEEK_END);
    long sz = ftell(f);
    fseek(f, 0, SEEK_SET);
    char *buf = (char *)malloc((size_t)sz + 1);
    if (!buf) { fclose(f); return NULL; }
    size_t n = fread(buf, 1, (size_t)sz, f);
    buf[n] = '\0';
    fclose(f);
    return buf;
}

static void print_json_str(const char *s) {
    putchar('"');
    for (; s && *s; s++) {
        if (*s == '"' || *s == '\\') putchar('\\');
        if (*s == '\n') { printf("\\n"); continue; }
        putchar(*s);
    }
    putchar('"');
}

static void print_diagnostics_json(const DiagList *diags, const ProofStats *stats, bool ok) {
    printf("{\n");
    printf("  \"status\": \"%s\",\n", ok ? "proven" : "rejected");
    printf("  \"proof_certificate\": {\n");
    printf("    \"total_obligations\": %d,\n", stats->total_obligations);
    printf("    \"proven_bounds\": %d,\n", stats->proven_bounds);
    printf("    \"proven_overflow\": %d,\n", stats->proven_overflow);
    printf("    \"proven_divzero\": %d,\n", stats->proven_divzero);
    printf("    \"proven_contracts\": %d,\n", stats->proven_contracts);
    printf("    \"proven_invariants\": %d,\n", stats->proven_invariants);
    printf("    \"proven_termination\": %d,\n", stats->proven_termination);
    printf("    \"proven_assertions\": %d,\n", stats->proven_assertions);
    printf("    \"proven_ownership\": %d\n", stats->proven_ownership);
    printf("  },\n");
    printf("  \"diagnostics\": [");
    for (int i = 0; i < diags->count; i++) {
        const Diagnostic *d = &diags->items[i];
        printf("%s\n    {\"kind\": \"%s\", \"file\": ",
               i > 0 ? "," : "",
               d->kind == DIAG_PROOF_FAILED ? "proof_failed" : "error");
        print_json_str(d->loc.file ? d->loc.file : "");
        printf(", \"line\": %d, \"col\": %d, \"code\": ", d->loc.line, d->loc.col);
        print_json_str(d->code ? d->code : "");
        printf(", \"message\": ");
        print_json_str(d->message ? d->message : "");
        printf(", \"counterexample\": ");
        print_json_str(d->counterexample ? d->counterexample : "");
        printf(", \"hint\": ");
        print_json_str(d->hint ? d->hint : "");
        printf("}");
    }
    printf("%s]\n}\n", diags->count > 0 ? "\n  " : "");
}

static void print_diagnostics_human(const DiagList *diags, const ProofStats *stats, bool ok) {
    if (ok) {
        fprintf(stderr,
                "[zc] PROVEN (%d obligations: %d bounds, %d overflow, %d divzero, %d contracts, %d invariants, %d termination, %d asserts, %d ownership)\n",
                stats->total_obligations, stats->proven_bounds, stats->proven_overflow,
                stats->proven_divzero, stats->proven_contracts, stats->proven_invariants,
                stats->proven_termination, stats->proven_assertions, stats->proven_ownership);
        return;
    }
    for (int i = 0; i < diags->count; i++) {
        const Diagnostic *d = &diags->items[i];
        fprintf(stderr, "%s:%d:%d: [%s] %s",
                d->loc.file ? d->loc.file : "<input>", d->loc.line, d->loc.col,
                d->code ? d->code : "ERR", d->message ? d->message : "");
        if (d->counterexample && d->counterexample[0]) {
            fprintf(stderr, " (counterexample: %s)", d->counterexample);
        }
        if (d->hint && d->hint[0]) {
            fprintf(stderr, " [hint: %s]", d->hint);
        }
        fprintf(stderr, "\n");
    }
}

static void print_ast_json(const Program *prog) {
    printf("{\n  \"structs\": [");
    for (int i = 0; i < prog->struct_count; i++) {
        const StructDecl *sd = prog->structs[i];
        printf("%s\n    {\"name\": ", i > 0 ? "," : "");
        print_json_str(sd->name);
        printf(", \"fields\": [");
        for (int f = 0; f < sd->field_count; f++) {
            printf("%s{\"name\": ", f > 0 ? ", " : "");
            print_json_str(sd->fields[f].name);
            printf(", \"type\": ");
            print_json_str(type_name(sd->fields[f].type));
            printf("}");
        }
        printf("]}");
    }
    printf("%s],\n  \"functions\": [", prog->struct_count > 0 ? "\n  " : "");
    for (int i = 0; i < prog->func_count; i++) {
        const FuncDecl *fn = prog->funcs[i];
        printf("%s\n    {\"name\": ", i > 0 ? "," : "");
        print_json_str(fn->name);
        printf(", \"pure\": %s, \"inline\": %s, \"return_type\": ",
               fn->is_pure ? "true" : "false", fn->is_inline ? "true" : "false");
        print_json_str(type_name(fn->ret_type));
        printf(", \"params\": [");
        for (int p = 0; p < fn->param_count; p++) {
            printf("%s{\"name\": ", p > 0 ? ", " : "");
            print_json_str(fn->params[p].name);
            printf(", \"type\": ");
            print_json_str(type_name(fn->params[p].type));
            printf("}");
        }
        printf("], \"requires_count\": %d, \"ensures_count\": %d}", fn->req_count, fn->ens_count);
    }
    printf("%s]\n}\n", prog->func_count > 0 ? "\n  " : "");
}

typedef struct {
    const char *loaded[128];
    int loaded_count;
    const char *active[64];
    int active_count;
    char *buffers[128];
    int buf_count;
} ImportCtx;

static void resolve_import_path(const char *importer, const char *imp, char *out, size_t out_sz) {
    /* First try relative to importer's directory */
    const char *slash = strrchr(importer, '/');
    if (slash && imp[0] != '/') {
        size_t dlen = (size_t)(slash - importer);
        snprintf(out, out_sz, "%.*s/%s", (int)dlen, importer, imp);
        FILE *f = fopen(out, "rb");
        if (f) { fclose(f); return; }
    }
    /* Fallback to direct path (relative to cwd) */
    snprintf(out, out_sz, "%s", imp);
}

static bool load_imports_into(Arena *arena, Program *root, const char *cur_file, Program *cur_prog, ImportCtx *ictx, DiagList *diags) {
    for (int i = 0; i < cur_prog->import_count; i++) {
        const char *imp = cur_prog->imports[i];
        char path_buf[1024];
        resolve_import_path(cur_file, imp, path_buf, sizeof(path_buf));

        /* Cycle check */
        for (int a = 0; a < ictx->active_count; a++) {
            if (strcmp(ictx->active[a], path_buf) == 0) {
                diag_push_hint(diags, DIAG_ERROR, (SrcLoc){cur_file, 1, 1}, "E_IMPORT_CYCLE",
                               "Circular module import detected", path_buf,
                               "Break the circular dependency between modules");
                return false;
            }
        }
        /* Deduplication check */
        bool seen = false;
        for (int l = 0; l < ictx->loaded_count; l++) {
            if (strcmp(ictx->loaded[l], path_buf) == 0) { seen = true; break; }
        }
        if (seen) continue;
        if (ictx->loaded_count >= 128 || ictx->active_count >= 64) {
            diag_push(diags, DIAG_ERROR, (SrcLoc){cur_file, 1, 1}, "E_IMPORT_LIMIT", "Maximum import limit reached", path_buf);
            return false;
        }

        char *isrc = read_entire_file(path_buf);
        if (!isrc) {
            diag_push_hint(diags, DIAG_ERROR, (SrcLoc){cur_file, 1, 1}, "E_IMPORT_NOT_FOUND",
                           "Failed to open imported module", path_buf,
                           "Check the import path relative to the source file or repo root");
            return false;
        }
        ictx->buffers[ictx->buf_count++] = isrc;
        char *path_copy = arena_strdup(arena, path_buf, strlen(path_buf));
        ictx->loaded[ictx->loaded_count++] = path_copy;
        ictx->active[ictx->active_count++] = path_copy;

        TokenList itoks = {0};
        if (!lex_source(arena, path_copy, isrc, &itoks, diags)) {
            free(itoks.items);
            return false;
        }
        Program *iprog = parse_program(arena, &itoks, diags);
        free(itoks.items);
        if (!iprog || diags->has_error) return false;

        if (!load_imports_into(arena, root, path_copy, iprog, ictx, diags)) return false;
        ictx->active_count--;

        /* Merge structs */
        if (iprog->struct_count > 0) {
            int total = root->struct_count + iprog->struct_count;
            StructDecl **ns = (StructDecl **)arena_alloc(arena, (size_t)total * sizeof(StructDecl *));
            memcpy(ns, iprog->structs, (size_t)iprog->struct_count * sizeof(StructDecl *));
            if (root->structs) memcpy(ns + iprog->struct_count, root->structs, (size_t)root->struct_count * sizeof(StructDecl *));
            root->structs = ns;
            root->struct_count = total;
        }
        /* Merge funcs */
        if (iprog->func_count > 0) {
            int total = root->func_count + iprog->func_count;
            FuncDecl **nf = (FuncDecl **)arena_alloc(arena, (size_t)total * sizeof(FuncDecl *));
            memcpy(nf, iprog->funcs, (size_t)iprog->func_count * sizeof(FuncDecl *));
            if (root->funcs) memcpy(nf + iprog->func_count, root->funcs, (size_t)root->func_count * sizeof(FuncDecl *));
            root->funcs = nf;
            root->func_count = total;
        }
    }
    return true;
}

int main(int argc, char **argv) {
    if (argc < 2) {
        fprintf(stderr, "Usage: zc <input.z> [-o <out_bin>] [--emit-c <out.c>] [--emit-smt2 <out.smt2>] [--verify-only] [--json] [--ast-json]\n");
        return 1;
    }

    const char *input_path = NULL;
    const char *out_bin = "a.out";
    const char *emit_c_path = NULL;
    const char *emit_smt2_path = NULL;
    bool verify_only = false;
    bool json_mode = false;
    bool ast_json_mode = false;

    for (int i = 1; i < argc; i++) {
        if (strcmp(argv[i], "-o") == 0 && i + 1 < argc) {
            out_bin = argv[++i];
        } else if (strcmp(argv[i], "--emit-c") == 0 && i + 1 < argc) {
            emit_c_path = argv[++i];
        } else if (strcmp(argv[i], "--emit-smt2") == 0 && i + 1 < argc) {
            emit_smt2_path = argv[++i];
        } else if (strcmp(argv[i], "--verify-only") == 0) {
            verify_only = true;
        } else if (strcmp(argv[i], "--json") == 0) {
            json_mode = true;
        } else if (strcmp(argv[i], "--ast-json") == 0) {
            ast_json_mode = true;
        } else if (argv[i][0] != '-') {
            input_path = argv[i];
        } else {
            fprintf(stderr, "Unknown option: %s\n", argv[i]);
            return 1;
        }
    }

    if (!input_path) {
        fprintf(stderr, "No input file specified\n");
        return 1;
    }

    char *src = read_entire_file(input_path);
    if (!src) {
        fprintf(stderr, "Failed to read file: %s\n", input_path);
        return 1;
    }

    Arena arena = {0};
    TokenList tokens = {0};
    DiagList diags = {0};
    ProofStats stats = {0};
    ImportCtx ictx = {0};
    bool ok = false;

    if (lex_source(&arena, input_path, src, &tokens, &diags)) {
        Program *prog = parse_program(&arena, &tokens, &diags);
        if (prog && !diags.has_error) {
            char *root_copy = arena_strdup(&arena, input_path, strlen(input_path));
            ictx.loaded[ictx.loaded_count++] = root_copy;
            ictx.active[ictx.active_count++] = root_copy;
            if (load_imports_into(&arena, prog, root_copy, prog, &ictx, &diags) &&
                typecheck_program(&arena, prog, &diags)) {
                if (ast_json_mode) {
                    print_ast_json(prog);
                    free(tokens.items);
                    free(diags.items);
                    free(src);
                    arena_free(&arena);
                    return 0;
                }
                if (emit_smt2_path) {
                    if (!emit_smt2_program(prog, emit_smt2_path)) {
                        diag_push(&diags, DIAG_ERROR, (SrcLoc){emit_smt2_path, 0, 0}, "E_SMT2", "Failed to write SMT-LIB2 file", NULL);
                    }
                }
                if (prove_program(&arena, prog, &diags, &stats)) {
                    ok = true;
                    if (!verify_only) {
                        char tmp_c[] = "/tmp/z_gen_XXXXXX.c";
                        const char *c_path = emit_c_path;
                        if (!c_path) {
                            int tfd = mkstemps(tmp_c, 2);
                            if (tfd < 0) {
                                diag_push(&diags, DIAG_ERROR, (SrcLoc){"/tmp", 0, 0}, "E_TMP", "Failed to create secure temporary C file", NULL);
                                ok = false;
                            } else {
                                close(tfd);
                                c_path = tmp_c;
                            }
                        }
                        if (ok && !codegen_c(prog, c_path, "z_rt.h")) {
                            diag_push(&diags, DIAG_ERROR, (SrcLoc){c_path, 0, 0}, "E_CODEGEN", "Failed to write generated C file", NULL);
                            ok = false;
                        } else if (ok && (!emit_c_path || strcmp(out_bin, "a.out") != 0)) {
                            char cmd[2048];
                            int written = snprintf(cmd, sizeof(cmd),
                                     "clang -std=c11 -D_DEFAULT_SOURCE -O3 -march=native -flto -Wno-parentheses-equality -Iruntime \"%s\" -o \"%s\"",
                                     c_path, out_bin);
                            if (written < 0 || (size_t)written >= sizeof(cmd)) {
                                diag_push(&diags, DIAG_ERROR, (SrcLoc){c_path, 0, 0}, "E_CC", "Compiler command line too long", NULL);
                                ok = false;
                            } else {
                                int rc = system(cmd);
                                if (rc != 0) {
                                    diag_push(&diags, DIAG_ERROR, (SrcLoc){c_path, 0, 0}, "E_CC", "C backend compilation failed", NULL);
                                    ok = false;
                                }
                            }
                        }
                        if (!emit_c_path && c_path) remove(tmp_c);
                    }
                }
            }
        }
    }

    if (json_mode) {
        print_diagnostics_json(&diags, &stats, ok);
    } else {
        print_diagnostics_human(&diags, &stats, ok);
    }

    for (int bi = 0; bi < ictx.buf_count; bi++) free(ictx.buffers[bi]);
    free(tokens.items);
    free(diags.items);
    free(src);
    arena_free(&arena);
    return ok ? 0 : 1;
}
