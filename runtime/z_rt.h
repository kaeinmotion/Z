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
#include <sys/stat.h>
#include <unistd.h>
#include "z_host.h"

static int z_process_argc;
static char **z_process_argv;

static inline void z_set_args(int argc, char **argv) {
    z_process_argc = argc;
    z_process_argv = argv;
}

static inline int64_t z_arg_count(void) {
    return z_process_argc;
}

static inline const char *z_arg_at(int64_t index) {
    if (index < 0 || index >= z_process_argc || !z_process_argv) return "";
    return z_process_argv[index];
}

/* Byte-oriented file access for self-hosted tools. Handles are checked slots. */
#define Z_FILE_SLOTS 256
static FILE *z_file_slots[Z_FILE_SLOTS];
static char z_file_paths[Z_FILE_SLOTS][4096];

static inline int64_t z_file_temp(void) {
    FILE *file = tmpfile();
    if (!file) return -1;
    for (int64_t i = 0; i < Z_FILE_SLOTS; i++) {
        if (!z_file_slots[i]) {
            z_file_slots[i] = file;
            z_file_paths[i][0] = '\0';
            return i;
        }
    }
    fclose(file);
    return -1;
}

static inline int64_t z_file_open(const char *path) {
    if (!path || strlen(path) >= sizeof(z_file_paths[0])) return -1;
    FILE *file = fopen(path, "rb");
    if (!file) return -1;
    for (int64_t i = 0; i < Z_FILE_SLOTS; i++) {
        if (!z_file_slots[i]) {
            z_file_slots[i] = file;
            strcpy(z_file_paths[i], path);
            return i;
        }
    }
    fclose(file);
    return -1;
}

static inline int64_t z_file_open_bytes(const int64_t *bytes, int64_t capacity, int64_t length) {
    char path[4096];
    if (!bytes || capacity < length || length < 1 || length >= (int64_t)sizeof(path)) return -1;
    for (int64_t i = 0; i < length; i++) {
        if (bytes[i] <= 0 || bytes[i] > 255) return -1;
        path[i] = (char)bytes[i];
    }
    path[length] = '\0';
    return z_file_open(path);
}

static inline int64_t z_file_path(int64_t handle, int64_t *output, int64_t capacity) {
    if (handle < 0 || handle >= Z_FILE_SLOTS || !z_file_slots[handle] ||
        !z_file_paths[handle][0] || !output || capacity < 0) return -1;
    size_t length = strlen(z_file_paths[handle]);
    if (length > (size_t)capacity) return -1;
    for (size_t i = 0; i < length; i++) output[i] = (unsigned char)z_file_paths[handle][i];
    return (int64_t)length;
}

static inline int64_t z_file_open_import(const char *base, const int64_t *source,
                                         int64_t length, int64_t start, int64_t end) {
    char path[4096];
    if (!base || !source || start < 0 || end <= start || end > length) return -1;
    const char *slash = strrchr(base, '/');
    size_t prefix = slash ? (size_t)(slash - base + 1) : 0;
    if (source[start] == '/') prefix = 0;
    if (prefix >= sizeof(path) || (uint64_t)(end - start) >= sizeof(path) - prefix) return -1;
    memcpy(path, base, prefix);
    for (int64_t i = start; i < end; i++) {
        if (source[i] <= 0 || source[i] > 255) return -1;
        path[prefix++] = (char)source[i];
    }
    path[prefix] = '\0';
    return z_file_open(path);
}

static inline int64_t z_file_open_child(int64_t handle, const int64_t *source,
                                       int64_t length, int64_t start, int64_t end) {
    if (handle < 0 || handle >= Z_FILE_SLOTS || !z_file_slots[handle] ||
        !z_file_paths[handle][0]) return -1;
    return z_file_open_import(z_file_paths[handle], source, length, start, end);
}

static inline bool z_file_rewind(int64_t handle) {
    return handle >= 0 && handle < Z_FILE_SLOTS && z_file_slots[handle] &&
           fseek(z_file_slots[handle], 0, SEEK_SET) == 0;
}

static inline bool z_file_same(int64_t first, int64_t second) {
    struct stat a, b;
    return first >= 0 && first < Z_FILE_SLOTS && second >= 0 && second < Z_FILE_SLOTS &&
           z_file_slots[first] && z_file_slots[second] &&
           fstat(fileno(z_file_slots[first]), &a) == 0 &&
           fstat(fileno(z_file_slots[second]), &b) == 0 &&
           a.st_dev == b.st_dev && a.st_ino == b.st_ino;
}

static inline int64_t z_file_create(const char *path) {
    if (!path) return -1;
    for (int64_t i = 0; i < Z_FILE_SLOTS; i++) {
        if (!z_file_slots[i]) {
            FILE *file = fopen(path, "wb");
            if (!file) return -1;
            z_file_slots[i] = file;
            z_file_paths[i][0] = '\0';
            return i;
        }
    }
    return -1;
}

static inline int64_t z_file_read_byte(int64_t handle) {
    if (handle < 0 || handle >= Z_FILE_SLOTS || !z_file_slots[handle]) return -1;
    int byte = fgetc(z_file_slots[handle]);
    if (byte == EOF && ferror(z_file_slots[handle])) {
        fprintf(stderr, "[z runtime] file read failed\n");
        exit(EXIT_FAILURE);
    }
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
    if (fclose(z_file_slots[handle]) != 0) {
        fprintf(stderr, "[z runtime] file close or flush failed\n");
        exit(EXIT_FAILURE);
    }
    z_file_slots[handle] = NULL;
    z_file_paths[handle][0] = '\0';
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
