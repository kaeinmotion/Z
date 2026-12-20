#ifndef Z_RT_H
#define Z_RT_H

#ifndef _DEFAULT_SOURCE
#define _DEFAULT_SOURCE
#endif

#include <stdint.h>
#include <stdbool.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* Byte-oriented file access for self-hosted tools. Handles are checked slots. */
#define Z_FILE_SLOTS 64
static FILE *z_file_slots[Z_FILE_SLOTS];

static inline int64_t z_file_open(const char *path) {
    FILE *file = fopen(path, "rb");
    if (!file) return -1;
    for (int64_t i = 0; i < Z_FILE_SLOTS; i++) {
        if (!z_file_slots[i]) {
            z_file_slots[i] = file;
            return i;
        }
    }
    fclose(file);
    return -1;
}

static inline int64_t z_file_create(const char *path) {
    FILE *file = fopen(path, "wb");
    if (!file) return -1;
    for (int64_t i = 0; i < Z_FILE_SLOTS; i++) {
        if (!z_file_slots[i]) {
            z_file_slots[i] = file;
            return i;
        }
    }
    fclose(file);
    return -1;
}

static inline int64_t z_file_read_byte(int64_t handle) {
    if (handle < 0 || handle >= Z_FILE_SLOTS || !z_file_slots[handle]) return -1;
    int byte = fgetc(z_file_slots[handle]);
    return byte == EOF ? -1 : byte;
}

static inline bool z_file_write_byte(int64_t handle, int64_t byte) {
    if (handle < 0 || handle >= Z_FILE_SLOTS || !z_file_slots[handle] || byte < 0 || byte > 255) return false;
    return fputc((unsigned char)byte, z_file_slots[handle]) != EOF;
}

static inline bool z_file_write_str(int64_t handle, const char *text) {
    if (handle < 0 || handle >= Z_FILE_SLOTS || !z_file_slots[handle] || !text) return false;
    size_t length = strlen(text);
    return fwrite(text, 1, length, z_file_slots[handle]) == length;
}

static inline void z_file_close(int64_t handle) {
    if (handle < 0 || handle >= Z_FILE_SLOTS || !z_file_slots[handle]) return;
    fclose(z_file_slots[handle]);
    z_file_slots[handle] = NULL;
}

#if defined(__clang__) || defined(__GNUC__)
#define Z_INLINE static inline __attribute__((always_inline))
#define Z_PURE __attribute__((pure))
#define Z_CONST __attribute__((const))
#define Z_ASSUME(cond) __builtin_assume(cond)
#define Z_RESTRICT __restrict__
#define Z_LIKELY(x) __builtin_expect(!!(x), 1)
#define Z_UNLIKELY(x) __builtin_expect(!!(x), 0)
#define Z_ASSUME_ALIGNED(ptr, align) __builtin_assume_aligned((ptr), (align))
#else
#define Z_INLINE static inline
#define Z_PURE
#define Z_CONST
#define Z_ASSUME(cond) ((void)0)
#define Z_RESTRICT
#define Z_LIKELY(x) (x)
#define Z_UNLIKELY(x) (x)
#define Z_ASSUME_ALIGNED(ptr, align) (ptr)
#endif

/* Overflow-safe, OOM-safe, 64-byte cache-line aligned zeroed allocation */
Z_INLINE void *z_alloc_aligned_zero(int64_t count, size_t elem_size) {
    if (Z_UNLIKELY(count < 0)) {
        fprintf(stderr, "[z runtime panic] negative allocation length: %lld\n", (long long)count);
        abort();
    }
    if (count == 0) {
        return NULL;
    }
    size_t ucount = (size_t)count;
    if (Z_UNLIKELY(elem_size > 0 && ucount > SIZE_MAX / elem_size)) {
        fprintf(stderr, "[z runtime panic] allocation size overflow\n");
        abort();
    }
    size_t total = ucount * elem_size;
    void *ptr = NULL;
    if (Z_UNLIKELY(posix_memalign(&ptr, 64, total) != 0 || !ptr)) {
        fprintf(stderr, "[z runtime panic] out of memory (%zu bytes)\n", total);
        abort();
    }
    memset(ptr, 0, total);
    return Z_ASSUME_ALIGNED(ptr, 64);
}

static inline void z_print_i64(int64_t v) {
    printf("%lld\n", (long long)v);
}

static inline void z_print_u64(uint64_t v) {
    printf("%llu\n", (unsigned long long)v);
}

static inline void z_print_f64(double v) {
    printf("%.15g\n", v);
}

static inline void z_print_bool(bool v) {
    printf("%s\n", v ? "true" : "false");
}

static inline void z_print_str(const char *s) {
    printf("%s\n", s ? s : "");
}

#endif
