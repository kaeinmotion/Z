#ifndef Z_HOST_H
#define Z_HOST_H

#include <stdbool.h>

/* Platform service used by compiler drivers to invoke the native C backend.
 * Paths are passed as argv entries and are never interpreted by a shell. */
bool z_host_compile_c(const char *source, const char *output,
                      const char *compiler_executable);
bool z_host_run_2(const char *executable, const char *first, const char *second);

#endif
