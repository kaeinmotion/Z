#include "z_rt.h"

int main(int argc, char **argv) {
    if (argc != 2) return 1;
    FILE *file = fopen(argv[1], "wb");
    if (!file) return 2;
    if (fputs("preserved", file) < 0 || fclose(file) != 0) return 3;
    for (int i = 0; i < Z_FILE_SLOTS; i++) {
        if (z_file_temp() < 0) return 4;
    }
    if (z_file_create(argv[1]) != -1) return 5;
    for (int i = 0; i < Z_FILE_SLOTS; i++) z_file_close(i);
    file = fopen(argv[1], "rb");
    if (!file) return 6;
    char contents[10] = {0};
    size_t size = fread(contents, 1, sizeof(contents) - 1, file);
    fclose(file);
    return size != 9 || strcmp(contents, "preserved") != 0;
}
