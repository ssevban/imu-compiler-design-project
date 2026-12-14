#ifndef AST_H
#define AST_H

#include "diag.h"
#include "util.h"

typedef enum { TY_INT, TY_BOOL, TY_FN, TY_ERROR } TypeKind;

typedef struct Type {
    TypeKind kind;
    struct Type *ret;      /* TY_FN */
    List *params;          /* TY_FN: Type* */
    Loc loc;
} Type;

typedef enum { OP_NEG, OP_NOT } UnOp;

typedef enum {
    OP_ADD, OP_SUB, OP_MUL, OP_DIV, OP_MOD,
    OP_LT, OP_LE, OP_GT, OP_GE, OP_EQ, OP_NE,
    OP_AND, OP_OR
} BinOp;

typedef struct Param {
    Type *type;
    char *name;
    Loc loc;
} Param;

typedef enum { E_INT, E_BOOL, E_VAR, E_UNARY, E_BINARY, E_COND, E_CALL, E_LAMBDA } ExprKind;

typedef struct Expr Expr;
typedef struct Stmt Stmt;

struct Expr {
    ExprKind kind;
    Loc loc;
    Type *type;            /* filled in by the type checker */
    int parens;
    int depth;
    union {
        long ival;
        int bval;
        char *name;
        struct { UnOp op; Expr *e; } unary;
        struct { BinOp op; Expr *l; Expr *r; } binary;
        struct { Expr *c; Expr *t; Expr *f; } cond;
        struct { Expr *fn; List *args; } call;
        struct { List *params; Expr *body_expr; Stmt *body_block; int id; } lambda;
    } u;
};

typedef enum { S_DECL, S_RETURN, S_IF, S_BLOCK, S_EXPR } StmtKind;

struct Stmt {
    StmtKind kind;
    Loc loc;
    union {
        struct { Type *type; char *name; Expr *init; } decl;
        Expr *ret;
        struct { Expr *c; Stmt *then_b; Stmt *else_b; } if_;   /* else_b: block, if or NULL */
        List *block;                                          /* Stmt* */
        Expr *expr;
    } u;
};

typedef enum { I_FUNC, I_GLOBAL } ItemKind;

typedef struct Item {
    ItemKind kind;
    Loc loc;
    Type *type;            /* I_FUNC: return type, I_GLOBAL: declared type */
    char *name;
    List *params;          /* I_FUNC: Param* */
    Stmt *body;            /* I_FUNC */
    Expr *init;            /* I_GLOBAL */
} Item;

typedef struct Program {
    List *items;           /* Item* */
} Program;

Type *type_basic(TypeKind k, Loc loc);
Type *type_fn(Type *ret, List *params, Loc loc);
char *type_str(const Type *t);

Expr *expr_new(ExprKind k, Loc loc);
Stmt *stmt_new(StmtKind k, Loc loc);
Param *param_new(Type *t, char *name, Loc loc);
Item *item_func(Type *ret, char *name, List *params, Stmt *body, Loc loc);
Item *item_global(Type *t, char *name, Expr *init, Loc loc);

const char *binop_str(BinOp op);

void ast_print(Program *p);
void ast_print_dot(Program *p, Buf *out);

#endif
