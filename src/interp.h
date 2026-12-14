#ifndef INTERP_H
#define INTERP_H

#include "ast.h"

/* runs a type-checked program directly on the AST; returns the exit code */
int interp(Program *p, List *value_order);

#endif
