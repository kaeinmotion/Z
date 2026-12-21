#ifndef AXIOM_COMMON_H
#define AXIOM_COMMON_H

#include <stdint.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct {
    const char *file;
    int line;
    int col;
} SrcLoc;

/* Arena allocator for zero-leak fast compiler memory management */
typedef struct ArenaBlock {
    struct ArenaBlock *next;
    size_t cap;
    size_t used;
    _Alignas(max_align_t) _Alignas(__int128) uint8_t data[];
} ArenaBlock;

typedef struct {
    ArenaBlock *head;
} Arena;

static inline void *arena_alloc(Arena *a, size_t size) {
    const size_t alignment = _Alignof(max_align_t) > _Alignof(__int128) ?
        _Alignof(max_align_t) : _Alignof(__int128);
    if (size > SIZE_MAX - (alignment - 1)) {
        fprintf(stderr, "Allocation size overflow\n");
        exit(1);
    }
    size = (size + alignment - 1) & ~(alignment - 1);
    if (!a->head || size > a->head->cap - a->head->used) {
        size_t cap = size > 65536 ? size : 65536;
        if (cap > SIZE_MAX - sizeof(ArenaBlock)) {
            fprintf(stderr, "Allocation size overflow\n");
            exit(1);
        }
        ArenaBlock *b = (ArenaBlock *)malloc(sizeof(ArenaBlock) + cap);
        if (!b) { fprintf(stderr, "Out of memory\n"); exit(1); }
        b->cap = cap;
        b->used = 0;
        b->next = a->head;
        a->head = b;
    }
    void *p = a->head->data + a->head->used;
    a->head->used += size;
    memset(p, 0, size);
    return p;
}

static inline char *arena_strdup(Arena *a, const char *s, size_t len) {
    char *p = (char *)arena_alloc(a, len + 1);
    memcpy(p, s, len);
    p[len] = '\0';
    return p;
}

static inline void arena_free(Arena *a) {
    ArenaBlock *b = a->head;
    while (b) {
        ArenaBlock *next = b->next;
        free(b);
        b = next;
    }
    a->head = NULL;
}

/* Structured diagnostics for AI agents */
typedef enum {
    DIAG_ERROR,
    DIAG_PROOF_FAILED,
    DIAG_PROVEN
} DiagKind;

typedef struct {
    DiagKind kind;
    SrcLoc loc;
    const char *code;
    const char *message;
    const char *counterexample; /* Optional JSON/text witness */
    const char *hint;           /* Actionable fix hint for AI agents */
} Diagnostic;

typedef struct {
    Diagnostic *items;
    int count;
    int cap;
    bool has_error;
} DiagList;

static inline void diag_push_hint(DiagList *dl, DiagKind kind, SrcLoc loc, const char *code, const char *msg, const char *cex, const char *hint) {
    if (dl->count >= dl->cap) {
        dl->cap = dl->cap ? dl->cap * 2 : 32;
        dl->items = (Diagnostic *)realloc(dl->items, (size_t)dl->cap * sizeof(Diagnostic));
    }
    dl->items[dl->count++] = (Diagnostic){kind, loc, code, msg, cex, hint};
    if (kind == DIAG_ERROR || kind == DIAG_PROOF_FAILED) {
        dl->has_error = true;
    }
}

static inline void diag_push(DiagList *dl, DiagKind kind, SrcLoc loc, const char *code, const char *msg, const char *cex) {
    diag_push_hint(dl, kind, loc, code, msg, cex, NULL);
}

#endif
