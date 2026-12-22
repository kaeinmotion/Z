#include <stdio.h>
static int costs[512];
int main(void) {
    int last = 0;
    for (int repeat = 0; repeat < 32; ++repeat) {
        for (int row = 0; row < 512; ++row) {
            for (int col = 0; col < 512; ++col) {
                int cell = (row * 17 + col * 31 + repeat) % 97 + 1;
                if (row == 0 && col == 0) costs[col] = cell;
                else if (row == 0) costs[col] = costs[col - 1] + cell;
                else if (col == 0) costs[col] += cell;
                else costs[col] = (costs[col] < costs[col - 1] ? costs[col] : costs[col - 1]) + cell;
            }
        }
        last = costs[511];
    }
    printf("%d\n", last);
    return 0;
}
