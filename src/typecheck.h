#ifndef TYPECHECK_H
#define TYPECHECK_H

#include "ast.h"

/* Annotates every Expr with its type and reports errors through diag.
   Returns the global constants (Item*) in the order they must be initialized. */
List *typecheck(Program *p);

int types_equal(const Type *a, const Type *b);
Item *find_global(Program *p, const char *name);

#endif
