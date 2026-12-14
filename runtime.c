#include <stdio.h>
#include <stdlib.h>

int fpl_print_int(int x) {
    printf("%d\n", x);
    return 0;
}

int fpl_print_bool(int b) {
    printf("%s\n", b ? "true" : "false");
    return 0;
}

void fpl_div_by_zero(void) {
    fflush(stdout);
    fprintf(stderr, "runtime error: division by zero\n");
    exit(1);
}
