#include "diag.h"
#include "util.h"

#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

typedef struct Diag {
    Loc loc;
    char *msg;
    int seq;
} Diag;

static List diags;

void diag_error(Loc loc, const char *fmt, ...) {
    va_list ap;
    va_start(ap, fmt);
    int n = vsnprintf(NULL, 0, fmt, ap);
    va_end(ap);
    char *msg = xmalloc((size_t)n + 1);
    va_start(ap, fmt);
    vsnprintf(msg, (size_t)n + 1, fmt, ap);
    va_end(ap);

    Diag *d = xmalloc(sizeof(Diag));
    d->loc = loc;
    d->msg = msg;
    d->seq = diags.len;
    list_push(&diags, d);
}

int diag_count(void) {
    return diags.len;
}

static int cmp_diag(const void *a, const void *b) {
    const Diag *x = *(Diag *const *)a;
    const Diag *y = *(Diag *const *)b;
    if (x->loc.line != y->loc.line) return x->loc.line - y->loc.line;
    if (x->loc.col != y->loc.col) return x->loc.col - y->loc.col;
    int c = strcmp(x->msg, y->msg);
    if (c) return c;
    return x->seq - y->seq;
}

void diag_print(const char *file) {
    qsort(diags.items, (size_t)diags.len, sizeof(void *), cmp_diag);
    for (int i = 0; i < diags.len; i++) {
        Diag *d = diags.items[i];
        if (i > 0) {
            Diag *p = diags.items[i - 1];
            if (p->loc.line == d->loc.line && p->loc.col == d->loc.col && !strcmp(p->msg, d->msg))
                continue;
        }
        fprintf(stderr, "%s:%d:%d: error: %s\n", file, d->loc.line, d->loc.col, d->msg);
    }
}
