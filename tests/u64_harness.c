#include <stdbool.h>
#include <stdint.h>

uint64_t z_forward_u64(uint64_t value);
bool z_greater_u64(uint64_t left, uint64_t right);

int main(void) {
	if (z_forward_u64(UINT64_MAX) != UINT64_MAX) return 1;
	if (!z_greater_u64(UINT64_MAX, 0)) return 2;
	if (z_greater_u64(0, UINT64_MAX)) return 3;
	if (z_greater_u64(UINT64_MAX, UINT64_MAX)) return 4;
	return 0;
}
