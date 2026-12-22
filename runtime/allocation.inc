static inline Z_PURE int64_t z_rt_allocation_bytes_8(int64_t count) {
    if (((count < 0LL) || (count > 1152921504606846975LL))) {
        return (-1LL);
    }
    return (count * 8LL);
}
