#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>

__attribute__((noinline))
void axpy_kernel(const double *a, const double *b, double *c, int64_t n) {
    for (int64_t i = 0; i < n; i++) {
        c[i] += a[i] * b[i] + 0.000001;
    }
}

int main(void) {
    int64_t n = 1024;
    double *a = (double *)calloc((size_t)n, sizeof(double));
    double *b = (double *)calloc((size_t)n, sizeof(double));
    double *c = (double *)calloc((size_t)n, sizeof(double));
    for (int64_t i = 0; i < n; i++) {
        a[i] = 1.0001;
        b[i] = 0.9999;
        c[i] = 0.0;
    }
    for (int it = 0; it < 1000000; it++) {
        axpy_kernel(a, b, c, n);
    }
    printf("%.15g\n", c[0]);
    free(a);
    free(b);
    free(c);
    return 0;
}
