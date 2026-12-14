#ifndef UTIL_H
#define UTIL_H

#include <stddef.h>

void *xmalloc(size_t size);
char *xstrdup(const char *s);
char *xsprintf(const char *fmt, ...);

typedef struct List {
    void **items;
    int len;
    int cap;
} List;

List *list_new(void);
void list_push(List *l, void *item);

typedef struct Buf {
    char *data;
    size_t len;
    size_t cap;
} Buf;

void buf_init(Buf *b);
void buf_printf(Buf *b, const char *fmt, ...);

#endif
