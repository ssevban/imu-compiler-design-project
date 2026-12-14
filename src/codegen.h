#ifndef CODEGEN_H
#define CODEGEN_H

#include "ast.h"

/* value_order: global constants in initialization order, from typecheck() */
char *codegen(Program *p, List *value_order);

#endif
