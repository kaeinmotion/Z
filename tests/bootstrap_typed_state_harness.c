#include "z_rt.h"

int64_t z_signature_word(const int64_t *source, int64_t source_len,
                         int64_t count, int64_t pos);
int64_t z_token_end(const int64_t *source, int64_t source_len,
                    int64_t count, int64_t pos);

#include "typed-state-signature.c"
