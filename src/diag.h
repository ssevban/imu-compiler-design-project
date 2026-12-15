#ifndef DIAG_H
#define DIAG_H

typedef struct Loc {
    int line;
    int col;
} Loc;

void diag_error(Loc loc, const char *fmt, ...);
int diag_count(void);
void diag_print(const char *file);
void diag_print_json(const char *file);

#endif
