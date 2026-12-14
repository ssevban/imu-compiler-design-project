#include "util.h"

#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

void *xmalloc(size_t size) {
    void *p = calloc(1, size ? size : 1);
    if (!p) {
        fprintf(stderr, "fplc: out of memory\n");
        exit(1);
    }
    return p;
}

char *xstrdup(const char *s) {
    size_t n = strlen(s) + 1;
    char *p = xmalloc(n);
    memcpy(p, s, n);
    return p;
}

char *xsprintf(const char *fmt, ...) {
    va_list ap;
    va_start(ap, fmt);
    int n = vsnprintf(NULL, 0, fmt, ap);
    va_end(ap);
    char *p = xmalloc((size_t)n + 1);
    va_start(ap, fmt);
    vsnprintf(p, (size_t)n + 1, fmt, ap);
    va_end(ap);
    return p;
}

List *list_new(void) {
    return xmalloc(sizeof(List));
}

void list_push(List *l, void *item) {
    if (l->len == l->cap) {
        l->cap = l->cap ? l->cap * 2 : 4;
        void **items = xmalloc(sizeof(void *) * (size_t)l->cap);
        if (l->len) memcpy(items, l->items, sizeof(void *) * (size_t)l->len);
        free(l->items);
        l->items = items;
    }
    l->items[l->len++] = item;
}

void buf_init(Buf *b) {
    b->cap = 256;
    b->len = 0;
    b->data = xmalloc(b->cap);
}

void buf_printf(Buf *b, const char *fmt, ...) {
    va_list ap;
    va_start(ap, fmt);
    int n = vsnprintf(NULL, 0, fmt, ap);
    va_end(ap);
    while (b->len + (size_t)n + 1 > b->cap) {
        b->cap *= 2;
        char *d = xmalloc(b->cap);
        memcpy(d, b->data, b->len);
        free(b->data);
        b->data = d;
    }
    va_start(ap, fmt);
    vsnprintf(b->data + b->len, (size_t)n + 1, fmt, ap);
    va_end(ap);
    b->len += (size_t)n;
}
