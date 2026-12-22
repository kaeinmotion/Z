#include "z_host.h"

#include <errno.h>
#include <limits.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <unistd.h>

/* The platform boundary owns process creation and waiting. */
static bool z_host_run(char *const argv[], bool search_path) {
    if (!argv || !argv[0]) return false;
    pid_t pid = fork();
    if (pid < 0) return false;
    if (pid == 0) {
        if (search_path) execvp(argv[0], argv);
        else execv(argv[0], argv);
        _exit(127);
    }
    int status;
    while (waitpid(pid, &status, 0) < 0) {
        if (errno != EINTR) return false;
    }
    return WIFEXITED(status) && WEXITSTATUS(status) == 0;
}

bool z_host_run_2(const char *executable, const char *first, const char *second) {
    if (!executable || !first || !second) return false;
    char *const argv[] = {(char *)executable, (char *)first, (char *)second, NULL};
    return z_host_run(argv, false);
}

static bool z_host_resolve_executable(const char *name, char resolved[PATH_MAX]) {
    if (strchr(name, '/')) return realpath(name, resolved) != NULL;

    const char *path = getenv("PATH");
    if (!path) return false;
    const char *entry = path;
    while (true) {
        const char *separator = strchr(entry, ':');
        size_t length = separator ? (size_t)(separator - entry) : strlen(entry);
        const char *directory = length == 0 ? "." : entry;
        char candidate[PATH_MAX];
        int written = length == 0
            ? snprintf(candidate, sizeof(candidate), "./%s", name)
            : snprintf(candidate, sizeof(candidate), "%.*s/%s", (int)length, directory, name);
        if (written >= 0 && (size_t)written < sizeof(candidate) &&
            access(candidate, X_OK) == 0 && realpath(candidate, resolved)) return true;
        if (!separator) break;
        entry = separator + 1;
    }
    return false;
}

bool z_host_compile_c(const char *source, const char *output,
                      const char *compiler_executable) {
    if (!source || !output || !compiler_executable) return false;

    char executable_path[PATH_MAX];
    if (!z_host_resolve_executable(compiler_executable, executable_path)) return false;
    char *separator = strrchr(executable_path, '/');
    if (!separator) return false;
    *separator = '\0';

    char runtime_dir[PATH_MAX];
    char host_source[PATH_MAX];
    int runtime_length = snprintf(runtime_dir, sizeof(runtime_dir), "%s/runtime", executable_path);
    int source_length = snprintf(host_source, sizeof(host_source), "%s/runtime/z_host.c", executable_path);
    if (runtime_length < 0 || (size_t)runtime_length >= sizeof(runtime_dir) ||
        source_length < 0 || (size_t)source_length >= sizeof(host_source)) return false;

    char *const argv[] = {"clang", "-std=c11", "-D_DEFAULT_SOURCE", "-O3",
        "-march=native", "-flto", "-Wno-parentheses-equality",
        "-I", runtime_dir, "-o", (char *)output, "-x", "c", "--",
        (char *)source, host_source, NULL};
    return z_host_run(argv, true);
}
