#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>

__attribute__((noinline))
double dot_f64(const double *a, const double *b, int64_t n) {
    double acc = 0.0;
    for (int64_t i = 0; i < n; i++) {
        acc += a[i] * b[i];
    }
    return acc;
}

int main(void) {
    int64_t n = 1000000;
    double *a = (double *)calloc((size_t)n, sizeof(double));
    double *b = (double *)calloc((size_t)n, sizeof(double));
    for (int64_t i = 0; i < n; i++) {
        a[i] = 1.000001;
        b[i] = 0.999999;
    }
    double total = 0.0;
    for (int it = 0; it < 500; it++) {
        a[it] += 0.000001;
        total += dot_f64(a, b, n);
    }
    printf("%.15g\n", total);
    free(a);
    free(b);
    return 0;
}
