#include "bootstrap-guarded-index.c"
#include <assert.h>

int main(void) {
    int64_t bytes[] = {105, 54, 52, 0};
    assert(z_byte_match(bytes, 4, 4, 0) == 1);
    assert(z_byte_match(bytes, 4, 4, 1) == 0);
    assert(z_call_valid(42) == 42);
    return 0;
}
