#include "z_rt.h"

bool z_parse_signature(const int64_t *source, int64_t source_len,
                       const int64_t *tokens, int64_t tokens_len,
                       int64_t count, int64_t start,
                       int64_t *output, int64_t output_len);

#include "bootstrap-mut-call.c"
