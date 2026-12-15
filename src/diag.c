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

static void sort_diags(void) {
    qsort(diags.items, (size_t)diags.len, sizeof(void *), cmp_diag);
}

static int is_duplicate(int i) {
    if (i == 0) return 0;
    const Diag *p = diags.items[i - 1];
    const Diag *d = diags.items[i];
    return p->loc.line == d->loc.line && p->loc.col == d->loc.col && !strcmp(p->msg, d->msg);
}

void diag_print(const char *file) {
    sort_diags();
    for (int i = 0; i < diags.len; i++) {
        if (is_duplicate(i)) continue;
        Diag *d = diags.items[i];
        fprintf(stderr, "%s:%d:%d: error: %s\n", file, d->loc.line, d->loc.col, d->msg);
    }
}

static void put_json_string(FILE *f, const char *s) {
    fputc('"', f);
    for (const unsigned char *p = (const unsigned char *)s; *p; p++) {
        if (*p == '"' || *p == '\\') fprintf(f, "\\%c", *p);
        else if (*p == '\n') fputs("\\n", f);
        else if (*p == '\t') fputs("\\t", f);
        else if (*p == '\r') fputs("\\r", f);
        else if (*p < 0x20) fprintf(f, "\\u%04x", *p);
        else fputc(*p, f);
    }
    fputc('"', f);
}

void diag_print_json(const char *file) {
    sort_diags();
    fputs("{\n  \"file\": ", stderr);
    put_json_string(stderr, file);
    fputs(",\n  \"errors\": [", stderr);
    int first = 1;
    for (int i = 0; i < diags.len; i++) {
        if (is_duplicate(i)) continue;
        Diag *d = diags.items[i];
        fprintf(stderr, "%s\n    {\"line\": %d, \"column\": %d, \"severity\": \"error\", \"message\": ",
                first ? "" : ",", d->loc.line, d->loc.col);
        put_json_string(stderr, d->msg);
        fputc('}', stderr);
        first = 0;
    }
    fputs("\n  ]\n}\n", stderr);
}
