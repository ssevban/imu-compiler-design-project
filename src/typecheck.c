#include "typecheck.h"

#include <string.h>

typedef struct Binding {
    char *name;
    Type *type;
    Loc loc;
    int level;             /* lambda nesting depth where the name was bound */
} Binding;

typedef struct Scope {
    List vars;             /* Binding* */
    struct Scope *parent;
} Scope;

typedef struct Ctx {
    Program *prog;
    int level;             /* current lambda nesting depth */
    Type *ret;             /* declared return type, or NULL while a lambda's is being inferred */
    Type *inferred;        /* lambda return type found so far */
    const char *fn_name;
} Ctx;

static Type *t_int, *t_bool, *t_error, *t_print_int, *t_print_bool;
static Loc no_loc;


int types_equal(const Type *a, const Type *b) {
    if (a->kind != b->kind) return 0;
    if (a->kind != TY_FN) return 1;
    if (!types_equal(a->ret, b->ret) || a->params->len != b->params->len) return 0;
    for (int i = 0; i < a->params->len; i++)
        if (!types_equal(a->params->items[i], b->params->items[i])) return 0;
    return 1;
}

static int has_error(const Type *t) {
    if (t->kind == TY_ERROR) return 1;
    if (t->kind != TY_FN) return 0;
    if (has_error(t->ret)) return 1;
    for (int i = 0; i < t->params->len; i++)
        if (has_error(t->params->items[i])) return 1;
    return 0;
}

/* the error type matches everything, so one mistake is reported once */
static int compatible(const Type *a, const Type *b) {
    return has_error(a) || has_error(b) || types_equal(a, b);
}

static int valid_type(Type *t) {
    if (t->kind != TY_FN) return 1;
    int ok = 1;
    if (t->ret->kind == TY_FN) {
        diag_error(t->loc, "function types cannot return a function: '%s'", type_str(t));
        ok = 0;
    } else if (!valid_type(t->ret)) {
        ok = 0;
    }
    for (int i = 0; i < t->params->len; i++)
        if (!valid_type(t->params->items[i])) ok = 0;
    return ok;
}

Item *find_global(Program *p, const char *name) {
    for (int i = 0; i < p->items->len; i++) {
        Item *it = p->items->items[i];
        if (!strcmp(it->name, name)) return it;
    }
    return NULL;
}

static Type *fn_type_of(Item *it) {
    List *ps = list_new();
    for (int i = 0; i < it->params->len; i++) list_push(ps, ((Param *)it->params->items[i])->type);
    return type_fn(it->type, ps, it->loc);
}

static Scope *scope_push(Scope *parent) {
    Scope *s = xmalloc(sizeof(Scope));
    s->parent = parent;
    return s;
}

static Binding *scope_find_local(Scope *s, const char *name) {
    for (int i = 0; i < s->vars.len; i++) {
        Binding *b = s->vars.items[i];
        if (!strcmp(b->name, name)) return b;
    }
    return NULL;
}

static void scope_add(Scope *s, char *name, Type *t, Loc loc, int level) {
    Binding *b = xmalloc(sizeof(Binding));
    b->name = name;
    b->type = t;
    b->loc = loc;
    b->level = level;
    list_push(&s->vars, b);
}

static void add_params(Scope *s, List *params, int level) {
    for (int i = 0; i < params->len; i++) {
        Param *p = params->items[i];
        valid_type(p->type);
        if (scope_find_local(s, p->name)) diag_error(p->loc, "duplicate parameter '%s'", p->name);
        else scope_add(s, p->name, p->type, p->loc, level);
    }
}

static Type *check_expr(Ctx *c, Scope *s, Expr *e);
static int check_block(Ctx *c, Scope *s, Stmt *block, int new_scope);

static Type *expect(Ctx *c, Scope *s, Expr *e, Type *want, const char *what) {
    Type *t = check_expr(c, s, e);
    if (!compatible(t, want))
        diag_error(e->loc, "%s must be %s, found %s", what, type_str(want), type_str(t));
    return t;
}

static Type *check_var(Ctx *c, Scope *s, Expr *e) {
    for (Scope *sc = s; sc; sc = sc->parent) {
        Binding *b = scope_find_local(sc, e->u.name);
        if (!b) continue;
        if (b->level < c->level) {
            diag_error(e->loc, "lambda cannot use '%s' from the enclosing function (closures are not supported)", e->u.name);
            return t_error;
        }
        return b->type;
    }
    Item *it = find_global(c->prog, e->u.name);
    if (it) return it->kind == I_FUNC ? fn_type_of(it) : it->type;
    if (!strcmp(e->u.name, "print_int")) return t_print_int;
    if (!strcmp(e->u.name, "print_bool")) return t_print_bool;
    diag_error(e->loc, "use of undeclared name '%s'", e->u.name);
    return t_error;
}

static Type *check_binary(Ctx *c, Scope *s, Expr *e) {
    BinOp op = e->u.binary.op;
    const char *sym = binop_str(op);
    char *what = xsprintf("operand of '%s'", sym);
    switch (op) {
    case OP_ADD: case OP_SUB: case OP_MUL: case OP_DIV: case OP_MOD:
        expect(c, s, e->u.binary.l, t_int, what);
        expect(c, s, e->u.binary.r, t_int, what);
        return t_int;
    case OP_LT: case OP_LE: case OP_GT: case OP_GE:
        expect(c, s, e->u.binary.l, t_int, what);
        expect(c, s, e->u.binary.r, t_int, what);
        return t_bool;
    case OP_AND: case OP_OR:
        expect(c, s, e->u.binary.l, t_bool, what);
        expect(c, s, e->u.binary.r, t_bool, what);
        return t_bool;
    case OP_EQ: case OP_NE: {
        Type *l = check_expr(c, s, e->u.binary.l);
        Type *r = check_expr(c, s, e->u.binary.r);
        if (has_error(l) || has_error(r)) return t_bool;
        if (l->kind == TY_FN || r->kind == TY_FN)
            diag_error(e->loc, "cannot compare functions with '%s'", sym);
        else if (!types_equal(l, r))
            diag_error(e->loc, "operands of '%s' have different types: %s and %s", sym, type_str(l), type_str(r));
        return t_bool;
    }
    }
    return t_error;
}

static const char *callee_name(Expr *fn) {
    return fn->kind == E_VAR ? xsprintf("'%s'", fn->u.name) : "the called expression";
}

static Type *check_call(Ctx *c, Scope *s, Expr *e) {
    Expr *fn = e->u.call.fn;
    List *args = e->u.call.args;
    Type *ft = check_expr(c, s, fn);
    if (has_error(ft) && ft->kind != TY_FN) {
        for (int i = 0; i < args->len; i++) check_expr(c, s, args->items[i]);
        return t_error;
    }
    if (ft->kind != TY_FN) {
        diag_error(fn->loc, "%s is not a function, it has type %s", callee_name(fn), type_str(ft));
        for (int i = 0; i < args->len; i++) check_expr(c, s, args->items[i]);
        return t_error;
    }
    if (args->len != ft->params->len) {
        diag_error(e->loc, "%s expects %d argument(s), found %d", callee_name(fn), ft->params->len, args->len);
        for (int i = 0; i < args->len; i++) check_expr(c, s, args->items[i]);
        return ft->ret;
    }
    for (int i = 0; i < args->len; i++) {
        Expr *a = args->items[i];
        Type *want = ft->params->items[i];
        Type *got = check_expr(c, s, a);
        if (!compatible(got, want))
            diag_error(a->loc, "argument %d of %s must be %s, found %s", i + 1, callee_name(fn), type_str(want), type_str(got));
    }
    return ft->ret;
}

static Type *check_lambda(Ctx *c, Scope *s, Expr *e) {
    Ctx inner = *c;
    inner.level = c->level + 1;
    inner.ret = NULL;
    inner.inferred = NULL;
    inner.fn_name = "lambda";
    Scope *ls = scope_push(s);
    add_params(ls, e->u.lambda.params, inner.level);
    Type *ret;
    if (e->u.lambda.body_expr) {
        ret = check_expr(&inner, ls, e->u.lambda.body_expr);
    } else {
        int returns = check_block(&inner, ls, e->u.lambda.body_block, 0);
        if (!returns) diag_error(e->loc, "missing return at the end of the lambda body");
        ret = inner.inferred ? inner.inferred : t_error;
    }
    if (ret->kind == TY_FN) {
        diag_error(e->loc, "a lambda cannot return a function");
        ret = t_error;
    }
    List *ps = list_new();
    for (int i = 0; i < e->u.lambda.params->len; i++)
        list_push(ps, ((Param *)e->u.lambda.params->items[i])->type);
    return type_fn(ret, ps, e->loc);
}

static Type *check_expr_inner(Ctx *c, Scope *s, Expr *e) {
    switch (e->kind) {
    case E_INT: return t_int;
    case E_BOOL: return t_bool;
    case E_VAR: return check_var(c, s, e);
    case E_UNARY:
        if (e->u.unary.op == OP_NEG) {
            expect(c, s, e->u.unary.e, t_int, "operand of unary '-'");
            return t_int;
        }
        expect(c, s, e->u.unary.e, t_bool, "operand of '!'");
        return t_bool;
    case E_BINARY: return check_binary(c, s, e);
    case E_COND: {
        expect(c, s, e->u.cond.c, t_bool, "condition of '?:'");
        Type *t = check_expr(c, s, e->u.cond.t);
        Type *f = check_expr(c, s, e->u.cond.f);
        if (has_error(t)) return f;
        if (has_error(f)) return t;
        if (!types_equal(t, f)) {
            diag_error(e->loc, "branches of '?:' have different types: %s and %s", type_str(t), type_str(f));
            return t_error;
        }
        return t;
    }
    case E_CALL: return check_call(c, s, e);
    case E_LAMBDA: return check_lambda(c, s, e);
    }
    return t_error;
}

static Type *check_expr(Ctx *c, Scope *s, Expr *e) {
    e->type = check_expr_inner(c, s, e);
    return e->type;
}

static void check_return(Ctx *c, Scope *s, Stmt *st) {
    Type *t = check_expr(c, s, st->u.ret);
    if (c->ret) {
        if (!compatible(t, c->ret))
            diag_error(st->u.ret->loc, "'%s' must return %s, found %s", c->fn_name, type_str(c->ret), type_str(t));
        return;
    }
    if (!c->inferred) c->inferred = t;
    else if (!compatible(t, c->inferred))
        diag_error(st->u.ret->loc, "lambda returns %s here but %s earlier", type_str(t), type_str(c->inferred));
}

/* returns 1 if the statement always executes a return */
static int check_stmt(Ctx *c, Scope *s, Stmt *st) {
    switch (st->kind) {
    case S_DECL: {
        valid_type(st->u.decl.type);
        Type *t = check_expr(c, s, st->u.decl.init);
        if (!compatible(t, st->u.decl.type))
            diag_error(st->u.decl.init->loc, "'%s' is declared as %s, but its value has type %s",
                       st->u.decl.name, type_str(st->u.decl.type), type_str(t));
        Binding *old = scope_find_local(s, st->u.decl.name);
        if (old)
            diag_error(st->loc, "'%s' is already defined in this block at line %d", st->u.decl.name, old->loc.line);
        else
            scope_add(s, st->u.decl.name, st->u.decl.type, st->loc, c->level);
        return 0;
    }
    case S_RETURN:
        check_return(c, s, st);
        return 1;
    case S_IF: {
        expect(c, s, st->u.if_.c, t_bool, "condition of 'if'");
        int t = check_block(c, s, st->u.if_.then_b, 1);
        if (!st->u.if_.else_b) return 0;
        int f = st->u.if_.else_b->kind == S_IF ? check_stmt(c, s, st->u.if_.else_b)
                                                : check_block(c, s, st->u.if_.else_b, 1);
        return t && f;
    }
    case S_BLOCK:
        return check_block(c, s, st, 1);
    case S_EXPR:
        check_expr(c, s, st->u.expr);
        return 0;
    }
    return 0;
}

static int check_block(Ctx *c, Scope *s, Stmt *block, int new_scope) {
    Scope *bs = new_scope ? scope_push(s) : s;
    int returns = 0;
    for (int i = 0; i < block->u.block->len; i++) {
        Stmt *st = block->u.block->items[i];
        if (returns) {
            diag_error(st->loc, "unreachable code after return");
            break;
        }
        returns = check_stmt(c, bs, st);
    }
    return returns;
}

static void check_function(Program *p, Item *it) {
    Ctx c = { p, 0, it->type, NULL, it->name };
    Scope *s = scope_push(NULL);
    add_params(s, it->params, 0);
    if (!check_block(&c, s, it->body, 0))
        diag_error(it->loc, "missing return at the end of function '%s'", it->name);
}

/* global constants used, directly or through function bodies, by an expression tree */
typedef struct Deps {
    Program *prog;
    List seen_fns;         /* Item*: functions already walked */
    List values;           /* Item*: global constants reached */
} Deps;

static int list_has(List *l, void *x) {
    for (int i = 0; i < l->len; i++)
        if (l->items[i] == x) return 1;
    return 0;
}

/* names bound by parameters and local declarations, which hide globals of the same name */
typedef struct Bound {
    const char *name;
    struct Bound *next;
} Bound;

static Bound *bound_add(Bound *b, const char *name) {
    Bound *n = xmalloc(sizeof(Bound));
    n->name = name;
    n->next = b;
    return n;
}

static int is_bound(Bound *b, const char *name) {
    for (; b; b = b->next)
        if (!strcmp(b->name, name)) return 1;
    return 0;
}

static Bound *bound_params(Bound *b, List *params) {
    for (int i = 0; i < params->len; i++) b = bound_add(b, ((Param *)params->items[i])->name);
    return b;
}

static Bound *deps_stmt(Deps *d, Bound *b, Stmt *st);

static void deps_expr(Deps *d, Bound *b, Expr *e) {
    switch (e->kind) {
    case E_INT: case E_BOOL: return;
    case E_VAR: {
        if (is_bound(b, e->u.name)) return;
        Item *it = find_global(d->prog, e->u.name);
        if (!it) return;
        if (it->kind == I_GLOBAL) {
            if (!list_has(&d->values, it)) list_push(&d->values, it);
        } else if (!list_has(&d->seen_fns, it)) {
            list_push(&d->seen_fns, it);
            deps_stmt(d, bound_params(NULL, it->params), it->body);
        }
        return;
    }
    case E_UNARY: deps_expr(d, b, e->u.unary.e); return;
    case E_BINARY: deps_expr(d, b, e->u.binary.l); deps_expr(d, b, e->u.binary.r); return;
    case E_COND: deps_expr(d, b, e->u.cond.c); deps_expr(d, b, e->u.cond.t); deps_expr(d, b, e->u.cond.f); return;
    case E_CALL:
        deps_expr(d, b, e->u.call.fn);
        for (int i = 0; i < e->u.call.args->len; i++) deps_expr(d, b, e->u.call.args->items[i]);
        return;
    case E_LAMBDA: {
        Bound *lb = bound_params(NULL, e->u.lambda.params);
        if (e->u.lambda.body_expr) deps_expr(d, lb, e->u.lambda.body_expr);
        else deps_stmt(d, lb, e->u.lambda.body_block);
        return;
    }
    }
}

/* returns the bound names visible after the statement */
static Bound *deps_stmt(Deps *d, Bound *b, Stmt *st) {
    switch (st->kind) {
    case S_DECL:
        deps_expr(d, b, st->u.decl.init);
        return bound_add(b, st->u.decl.name);
    case S_RETURN: deps_expr(d, b, st->u.ret); return b;
    case S_IF:
        deps_expr(d, b, st->u.if_.c);
        deps_stmt(d, b, st->u.if_.then_b);
        if (st->u.if_.else_b) deps_stmt(d, b, st->u.if_.else_b);
        return b;
    case S_BLOCK: {
        Bound *inner = b;
        for (int i = 0; i < st->u.block->len; i++) inner = deps_stmt(d, inner, st->u.block->items[i]);
        return b;
    }
    case S_EXPR: deps_expr(d, b, st->u.expr); return b;
    }
    return b;
}

static List *global_deps(Program *p, Item *g) {
    Deps *d = xmalloc(sizeof(Deps));
    d->prog = p;
    deps_expr(d, NULL, g->init);
    return &d->values;
}

typedef struct OrderState {
    Program *prog;
    List *order;
    List visiting;
    List **deps;           /* per item index: global constants it depends on */
} OrderState;

static int item_index(Program *p, Item *it) {
    for (int i = 0; i < p->items->len; i++)
        if (p->items->items[i] == it) return i;
    return -1;
}

static void visit(OrderState *o, Item *g) {
    if (list_has(o->order, g)) return;
    if (list_has(&o->visiting, g)) {
        diag_error(g->loc, "global '%s' depends on its own value", g->name);
        return;
    }
    list_push(&o->visiting, g);
    List *ds = o->deps[item_index(o->prog, g)];
    for (int i = 0; i < ds->len; i++) visit(o, ds->items[i]);
    list_push(o->order, g);
}

static List *value_order(Program *p) {
    OrderState o = { p, list_new(), { 0 }, xmalloc(sizeof(List *) * (size_t)(p->items->len + 1)) };
    int cyclic = 0;
    for (int i = 0; i < p->items->len; i++) {
        Item *it = p->items->items[i];
        if (it->kind != I_GLOBAL) continue;
        o.deps[i] = global_deps(p, it);
        if (list_has(o.deps[i], it)) {
            diag_error(it->loc, "global '%s' depends on its own value", it->name);
            cyclic = 1;
        }
    }
    if (cyclic) return o.order;
    for (int i = 0; i < p->items->len; i++) {
        Item *it = p->items->items[i];
        if (it->kind == I_GLOBAL) visit(&o, it);
    }
    return o.order;
}

List *typecheck(Program *p) {
    t_int = type_basic(TY_INT, no_loc);
    t_bool = type_basic(TY_BOOL, no_loc);
    t_error = type_basic(TY_ERROR, no_loc);
    List *pi = list_new();
    list_push(pi, t_int);
    t_print_int = type_fn(t_int, pi, no_loc);
    List *pb = list_new();
    list_push(pb, t_bool);
    t_print_bool = type_fn(t_int, pb, no_loc);

    for (int i = 0; i < p->items->len; i++) {
        Item *it = p->items->items[i];
        if (!strcmp(it->name, "print_int") || !strcmp(it->name, "print_bool"))
            diag_error(it->loc, "'%s' is a built-in and cannot be redefined", it->name);
        for (int j = 0; j < i; j++) {
            Item *prev = p->items->items[j];
            if (!strcmp(prev->name, it->name)) {
                diag_error(it->loc, "'%s' is already defined at line %d", it->name, prev->loc.line);
                break;
            }
        }
        valid_type(it->type);
        if (it->kind == I_FUNC && it->type->kind == TY_FN)
            diag_error(it->loc, "function '%s' cannot return a function", it->name);
    }

    Item *main_fn = find_global(p, "main");
    Loc start = { 1, 1 };
    if (!main_fn || main_fn->kind != I_FUNC) {
        diag_error(main_fn ? main_fn->loc : start, "program has no 'int main()' function");
    } else {
        if (main_fn->params->len) diag_error(main_fn->loc, "'main' cannot have parameters");
        if (main_fn->type->kind != TY_INT) diag_error(main_fn->loc, "'main' must return int");
    }

    for (int i = 0; i < p->items->len; i++) {
        Item *it = p->items->items[i];
        if (it->kind == I_FUNC) {
            check_function(p, it);
        } else {
            Ctx c = { p, 0, NULL, NULL, it->name };
            Type *t = check_expr(&c, NULL, it->init);
            if (!compatible(t, it->type))
                diag_error(it->init->loc, "'%s' is declared as %s, but its value has type %s",
                           it->name, type_str(it->type), type_str(t));
        }
    }
    if (diag_count() > 0) return list_new();
    return value_order(p);
}
