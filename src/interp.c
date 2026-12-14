#include "interp.h"
#include "typecheck.h"

#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

/* Reference semantics used as a test oracle: shares only the parser and type checker with codegen. */

typedef enum { V_INT, V_BOOL, V_FUNC, V_LAMBDA, V_BUILTIN } VKind;

typedef struct Value {
    VKind kind;
    int32_t i;             /* V_INT, V_BOOL (0/1), V_BUILTIN (0 = print_int, 1 = print_bool) */
    Item *fn;              /* V_FUNC */
    Expr *lambda;          /* V_LAMBDA */
} Value;

typedef struct Env {
    char *name;
    Value v;
    struct Env *next;
} Env;

static Program *prog;
static Value *globals;     /* indexed like prog->items */

static Value vint(int32_t i) { Value v = { V_INT, i, NULL, NULL }; return v; }
static Value vbool(int b) { Value v = { V_BOOL, b ? 1 : 0, NULL, NULL }; return v; }

static int32_t wrap(int64_t x) {
    return (int32_t)(uint32_t)(uint64_t)x;
}

static Env *bind(Env *env, char *name, Value v) {
    Env *e = xmalloc(sizeof(Env));
    e->name = name;
    e->v = v;
    e->next = env;
    return e;
}

static Value eval(Env *env, Expr *e);
static Value call(Value f, Value *args, int n);

static Value lookup(Env *env, const char *name) {
    for (; env; env = env->next)
        if (!strcmp(env->name, name)) return env->v;
    for (int i = 0; i < prog->items->len; i++) {
        Item *it = prog->items->items[i];
        if (strcmp(it->name, name)) continue;
        if (it->kind == I_GLOBAL) return globals[i];
        Value v = { V_FUNC, 0, it, NULL };
        return v;
    }
    Value b = { V_BUILTIN, strcmp(name, "print_int") ? 1 : 0, NULL, NULL };
    return b;
}

static void div_by_zero(void) {
    fflush(stdout);
    fprintf(stderr, "runtime error: division by zero\n");
    exit(1);
}

static Value eval_binary(Env *env, Expr *e) {
    BinOp op = e->u.binary.op;
    if (op == OP_AND) return eval(env, e->u.binary.l).i ? eval(env, e->u.binary.r) : vbool(0);
    if (op == OP_OR) return eval(env, e->u.binary.l).i ? vbool(1) : eval(env, e->u.binary.r);
    Value a = eval(env, e->u.binary.l);
    Value b = eval(env, e->u.binary.r);
    int64_t x = a.i, y = b.i;
    switch (op) {
    case OP_ADD: return vint(wrap(x + y));
    case OP_SUB: return vint(wrap(x - y));
    case OP_MUL: return vint(wrap(x * y));
    case OP_DIV: if (y == 0) div_by_zero(); return vint(wrap(x / y));
    case OP_MOD: if (y == 0) div_by_zero(); return vint(wrap(x % y));
    case OP_LT: return vbool(x < y);
    case OP_LE: return vbool(x <= y);
    case OP_GT: return vbool(x > y);
    case OP_GE: return vbool(x >= y);
    case OP_EQ: return vbool(x == y);
    case OP_NE: return vbool(x != y);
    default: return vint(0);
    }
}

static Value eval(Env *env, Expr *e) {
    switch (e->kind) {
    case E_INT: return vint((int32_t)e->u.ival);
    case E_BOOL: return vbool(e->u.bval);
    case E_VAR: return lookup(env, e->u.name);
    case E_UNARY: {
        Value v = eval(env, e->u.unary.e);
        return e->u.unary.op == OP_NEG ? vint(wrap(-(int64_t)v.i)) : vbool(!v.i);
    }
    case E_BINARY: return eval_binary(env, e);
    case E_COND: return eval(env, e->u.cond.c).i ? eval(env, e->u.cond.t) : eval(env, e->u.cond.f);
    case E_CALL: {
        Value f = eval(env, e->u.call.fn);
        int n = e->u.call.args->len;
        Value *args = xmalloc(sizeof(Value) * (size_t)(n + 1));
        for (int i = 0; i < n; i++) args[i] = eval(env, e->u.call.args->items[i]);
        Value r = call(f, args, n);
        free(args);
        return r;
    }
    case E_LAMBDA: {
        Value v = { V_LAMBDA, 0, NULL, e };
        return v;
    }
    }
    return vint(0);
}

typedef struct Flow {
    int returned;
    Value v;
} Flow;

static Flow exec_block(Env *env, Stmt *block);

static Flow exec(Env **env, Stmt *s) {
    Flow none = { 0, { V_INT, 0, NULL, NULL } };
    switch (s->kind) {
    case S_DECL:
        *env = bind(*env, s->u.decl.name, eval(*env, s->u.decl.init));
        return none;
    case S_RETURN: {
        Flow f = { 1, eval(*env, s->u.ret) };
        return f;
    }
    case S_IF:
        if (eval(*env, s->u.if_.c).i) return exec_block(*env, s->u.if_.then_b);
        if (!s->u.if_.else_b) return none;
        if (s->u.if_.else_b->kind == S_IF) {
            Env *inner = *env;
            return exec(&inner, s->u.if_.else_b);
        }
        return exec_block(*env, s->u.if_.else_b);
    case S_BLOCK:
        return exec_block(*env, s);
    case S_EXPR:
        eval(*env, s->u.expr);
        return none;
    }
    return none;
}

static Flow exec_block(Env *env, Stmt *block) {
    for (int i = 0; i < block->u.block->len; i++) {
        Flow f = exec(&env, block->u.block->items[i]);
        if (f.returned) return f;
    }
    Flow none = { 0, { V_INT, 0, NULL, NULL } };
    return none;
}

static Env *bind_params(List *params, Value *args) {
    Env *env = NULL;
    for (int i = 0; i < params->len; i++) env = bind(env, ((Param *)params->items[i])->name, args[i]);
    return env;
}

static Value call(Value f, Value *args, int n) {
    (void)n;
    switch (f.kind) {
    case V_BUILTIN:
        if (f.i == 0) printf("%d\n", args[0].i);
        else printf("%s\n", args[0].i ? "true" : "false");
        return vint(0);
    case V_FUNC:
        return exec_block(bind_params(f.fn->params, args), f.fn->body).v;
    case V_LAMBDA: {
        Env *env = bind_params(f.lambda->u.lambda.params, args);
        if (f.lambda->u.lambda.body_expr) return eval(env, f.lambda->u.lambda.body_expr);
        return exec_block(env, f.lambda->u.lambda.body_block).v;
    }
    default:
        return vint(0);
    }
}

int interp(Program *p, List *value_order) {
    prog = p;
    globals = xmalloc(sizeof(Value) * (size_t)(p->items->len + 1));
    for (int i = 0; i < value_order->len; i++) {
        Item *g = value_order->items[i];
        for (int j = 0; j < p->items->len; j++)
            if (p->items->items[j] == g) globals[j] = eval(NULL, g->init);
    }
    Value m = { V_FUNC, 0, find_global(p, "main"), NULL };
    call(m, NULL, 0);
    fflush(stdout);
    return 0;
}
