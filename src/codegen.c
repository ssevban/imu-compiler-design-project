#include "codegen.h"
#include "typecheck.h"

#include <stdio.h>
#include <string.h>

/* user identifiers never contain '.', so temporaries (%t.N), labels (then.N) and
   mangled globals (@fpl.f, @fpl.val.x) cannot clash with them */

typedef struct Var {
    char *name;
    char *operand;
    Type *type;
    struct Var *next;
} Var;

typedef struct Ctx {
    Buf *buf;
    int tmp;
    int lbl;
    char *block;           /* label of the block instructions are currently appended to */
    int terminated;        /* the current block already ended with ret */
} Ctx;

static Program *prog;
static Buf lifted;

static const char *llty(const Type *t) {
    switch (t->kind) {
    case TY_INT: return "i32";
    case TY_BOOL: return "i1";
    case TY_FN: return "ptr";
    case TY_ERROR: break;
    }
    fprintf(stderr, "fplc: internal error: error type reached codegen\n");
    return "i32";
}

static const char *zero(const Type *t) {
    return t->kind == TY_BOOL ? "false" : t->kind == TY_FN ? "null" : "0";
}

static char *fresh(Ctx *c) {
    return xsprintf("%%t.%d", ++c->tmp);
}

static void instr(Ctx *c, const char *s) {
    buf_printf(c->buf, "  %s\n", s);
}

static void start(Ctx *c, char *label) {
    buf_printf(c->buf, "%s:\n", label);
    c->block = label;
    c->terminated = 0;
}

static Var *bind(Var *env, char *name, char *operand, Type *t) {
    Var *v = xmalloc(sizeof(Var));
    v->name = name;
    v->operand = operand;
    v->type = t;
    v->next = env;
    return v;
}

static char *gen_expr(Ctx *c, Var *env, Expr *e);
static void emit_function(const char *name, List *params, Type *ret, Stmt *body, Expr *body_expr);

static char *gen_var(Ctx *c, Var *env, Expr *e) {
    for (Var *v = env; v; v = v->next)
        if (!strcmp(v->name, e->u.name)) return v->operand;
    Item *it = find_global(prog, e->u.name);
    if (!it || it->kind == I_FUNC) return xsprintf("@fpl.%s", e->u.name);
    char *t = fresh(c);
    instr(c, xsprintf("%s = load %s, ptr @fpl.val.%s", t, llty(e->type), e->u.name));
    return t;
}

static char *gen_short_circuit(Ctx *c, Var *env, Expr *e) {
    int is_and = e->u.binary.op == OP_AND;
    char *a = gen_expr(c, env, e->u.binary.l);
    char *a_end = c->block;
    int n = ++c->lbl;
    char *rhs = xsprintf("rhs.%d", n), *join = xsprintf("join.%d", n);
    if (is_and) instr(c, xsprintf("br i1 %s, label %%%s, label %%%s", a, rhs, join));
    else instr(c, xsprintf("br i1 %s, label %%%s, label %%%s", a, join, rhs));
    start(c, rhs);
    char *b = gen_expr(c, env, e->u.binary.r);
    char *b_end = c->block;
    instr(c, xsprintf("br label %%%s", join));
    start(c, join);
    char *t = fresh(c);
    instr(c, xsprintf("%s = phi i1 [ %s, %%%s ], [ %s, %%%s ]", t, is_and ? "false" : "true", a_end, b, b_end));
    return t;
}

static char *gen_divmod(Ctx *c, Var *env, Expr *e) {
    char *a = gen_expr(c, env, e->u.binary.l);
    char *b = gen_expr(c, env, e->u.binary.r);
    int n = ++c->lbl;
    char *z = fresh(c);
    instr(c, xsprintf("%s = icmp eq i32 %s, 0", z, b));
    instr(c, xsprintf("br i1 %s, label %%divzero.%d, label %%div.%d", z, n, n));
    start(c, xsprintf("divzero.%d", n));
    instr(c, "call void @fpl_div_by_zero()");
    instr(c, "unreachable");
    start(c, xsprintf("div.%d", n));
    /* sdiv/srem of INT_MIN by -1 is undefined in LLVM: divide by 1 instead, negating for '/' */
    char *m1 = fresh(c), *d = fresh(c), *q = fresh(c);
    instr(c, xsprintf("%s = icmp eq i32 %s, -1", m1, b));
    instr(c, xsprintf("%s = select i1 %s, i32 1, i32 %s", d, m1, b));
    if (e->u.binary.op == OP_MOD) {
        instr(c, xsprintf("%s = srem i32 %s, %s", q, a, d));
        return q;
    }
    char *neg = fresh(c), *r = fresh(c);
    instr(c, xsprintf("%s = sdiv i32 %s, %s", q, a, d));
    instr(c, xsprintf("%s = sub i32 0, %s", neg, a));
    instr(c, xsprintf("%s = select i1 %s, i32 %s, i32 %s", r, m1, neg, q));
    return r;
}

static char *gen_binary(Ctx *c, Var *env, Expr *e) {
    BinOp op = e->u.binary.op;
    if (op == OP_AND || op == OP_OR) return gen_short_circuit(c, env, e);
    if (op == OP_DIV || op == OP_MOD) return gen_divmod(c, env, e);
    char *a = gen_expr(c, env, e->u.binary.l);
    char *b = gen_expr(c, env, e->u.binary.r);
    const char *opcode = NULL;
    switch (op) {
    case OP_ADD: opcode = "add i32"; break;
    case OP_SUB: opcode = "sub i32"; break;
    case OP_MUL: opcode = "mul i32"; break;
    case OP_LT: opcode = "icmp slt i32"; break;
    case OP_LE: opcode = "icmp sle i32"; break;
    case OP_GT: opcode = "icmp sgt i32"; break;
    case OP_GE: opcode = "icmp sge i32"; break;
    case OP_EQ: opcode = xsprintf("icmp eq %s", llty(e->u.binary.l->type)); break;
    case OP_NE: opcode = xsprintf("icmp ne %s", llty(e->u.binary.l->type)); break;
    default: break;
    }
    char *t = fresh(c);
    instr(c, xsprintf("%s = %s %s, %s", t, opcode, a, b));
    return t;
}

static char *gen_cond(Ctx *c, Var *env, Expr *e) {
    char *cv = gen_expr(c, env, e->u.cond.c);
    int n = ++c->lbl;
    char *then_l = xsprintf("then.%d", n), *else_l = xsprintf("else.%d", n), *join_l = xsprintf("join.%d", n);
    instr(c, xsprintf("br i1 %s, label %%%s, label %%%s", cv, then_l, else_l));
    start(c, then_l);
    char *a = gen_expr(c, env, e->u.cond.t);
    char *a_end = c->block;
    instr(c, xsprintf("br label %%%s", join_l));
    start(c, else_l);
    char *b = gen_expr(c, env, e->u.cond.f);
    char *b_end = c->block;
    instr(c, xsprintf("br label %%%s", join_l));
    start(c, join_l);
    char *t = fresh(c);
    instr(c, xsprintf("%s = phi %s [ %s, %%%s ], [ %s, %%%s ]", t, llty(e->type), a, a_end, b, b_end));
    return t;
}

static char *gen_call(Ctx *c, Var *env, Expr *e) {
    char *f = gen_expr(c, env, e->u.call.fn);
    List *args = e->u.call.args;
    Buf a;
    buf_init(&a);
    for (int i = 0; i < args->len; i++) {
        Expr *arg = args->items[i];
        char *v = gen_expr(c, env, arg);
        buf_printf(&a, "%s%s %s", i ? ", " : "", llty(arg->type), v);
    }
    char *t = fresh(c);
    instr(c, xsprintf("%s = call %s %s(%s)", t, llty(e->type), f, a.data));
    return t;
}

static char *gen_expr(Ctx *c, Var *env, Expr *e) {
    switch (e->kind) {
    case E_INT: return xsprintf("%ld", e->u.ival);
    case E_BOOL: return e->u.bval ? "true" : "false";
    case E_VAR: return gen_var(c, env, e);
    case E_UNARY: {
        char *v = gen_expr(c, env, e->u.unary.e);
        char *t = fresh(c);
        if (e->u.unary.op == OP_NEG) instr(c, xsprintf("%s = sub i32 0, %s", t, v));
        else instr(c, xsprintf("%s = xor i1 %s, true", t, v));
        return t;
    }
    case E_BINARY: return gen_binary(c, env, e);
    case E_COND: return gen_cond(c, env, e);
    case E_CALL: return gen_call(c, env, e);
    case E_LAMBDA: {
        /* the type checker rejects captures, so the lifted body needs no environment */
        char *name = xsprintf("@fpl.lambda.%d", e->u.lambda.id);
        emit_function(name, e->u.lambda.params, e->type->ret, e->u.lambda.body_block, e->u.lambda.body_expr);
        return name;
    }
    }
    return "0";
}

static Var *gen_stmt(Ctx *c, Var *env, Stmt *s);

static void gen_block(Ctx *c, Var *env, Stmt *block) {
    for (int i = 0; i < block->u.block->len && !c->terminated; i++)
        env = gen_stmt(c, env, block->u.block->items[i]);
}

static void gen_if(Ctx *c, Var *env, Stmt *s) {
    char *cv = gen_expr(c, env, s->u.if_.c);
    int n = ++c->lbl;
    char *then_l = xsprintf("then.%d", n), *else_l = xsprintf("else.%d", n), *join_l = xsprintf("join.%d", n);
    Stmt *els = s->u.if_.else_b;
    instr(c, xsprintf("br i1 %s, label %%%s, label %%%s", cv, then_l, els ? else_l : join_l));
    start(c, then_l);
    gen_block(c, env, s->u.if_.then_b);
    int then_returns = c->terminated;
    if (!then_returns) instr(c, xsprintf("br label %%%s", join_l));
    int else_returns = 0;
    if (els) {
        start(c, else_l);
        if (els->kind == S_IF) gen_if(c, env, els);
        else gen_block(c, env, els);
        else_returns = c->terminated;
        if (!else_returns) instr(c, xsprintf("br label %%%s", join_l));
    }
    if (els && then_returns && else_returns) {
        c->terminated = 1;
        return;
    }
    start(c, join_l);
}

static Var *gen_stmt(Ctx *c, Var *env, Stmt *s) {
    switch (s->kind) {
    case S_DECL:
        return bind(env, s->u.decl.name, gen_expr(c, env, s->u.decl.init), s->u.decl.type);
    case S_RETURN: {
        char *v = gen_expr(c, env, s->u.ret);
        instr(c, xsprintf("ret %s %s", llty(s->u.ret->type), v));
        c->terminated = 1;
        return env;
    }
    case S_IF:
        gen_if(c, env, s);
        return env;
    case S_BLOCK:
        gen_block(c, env, s);
        return env;
    case S_EXPR:
        gen_expr(c, env, s->u.expr);
        return env;
    }
    return env;
}

static void emit_function(const char *name, List *params, Type *ret, Stmt *body, Expr *body_expr) {
    Buf b;
    buf_init(&b);
    Ctx c = { &b, 0, 0, "entry", 0 };
    Var *env = NULL;
    Buf ps;
    buf_init(&ps);
    for (int i = 0; i < params->len; i++) {
        Param *p = params->items[i];
        char *op = xsprintf("%%arg.%s", p->name);
        env = bind(env, p->name, op, p->type);
        buf_printf(&ps, "%s%s %s", i ? ", " : "", llty(p->type), op);
    }
    if (body_expr) {
        char *v = gen_expr(&c, env, body_expr);
        instr(&c, xsprintf("ret %s %s", llty(ret), v));
    } else {
        gen_block(&c, env, body);
    }
    buf_printf(&lifted, "define internal %s %s(%s) {\nentry:\n%s}\n\n", llty(ret), name, ps.data, b.data);
}

static const char *prelude =
    "declare i32 @fpl_print_int(i32)\n"
    "declare i32 @fpl_print_bool(i32)\n"
    "declare void @fpl_div_by_zero() noreturn\n"
    "\n"
    "define internal i32 @fpl.print_int(i32 %x) {\n"
    "entry:\n"
    "  %r = call i32 @fpl_print_int(i32 %x)\n"
    "  ret i32 %r\n"
    "}\n"
    "\n"
    "define internal i32 @fpl.print_bool(i1 %b) {\n"
    "entry:\n"
    "  %w = zext i1 %b to i32\n"
    "  %r = call i32 @fpl_print_bool(i32 %w)\n"
    "  ret i32 %r\n"
    "}\n"
    "\n";

char *codegen(Program *p, List *value_order) {
    prog = p;
    buf_init(&lifted);
    Buf out;
    buf_init(&out);
    buf_printf(&out, "%s", prelude);
    for (int i = 0; i < p->items->len; i++) {
        Item *it = p->items->items[i];
        if (it->kind == I_GLOBAL)
            buf_printf(&out, "@fpl.val.%s = internal global %s %s\n", it->name, llty(it->type), zero(it->type));
    }
    buf_printf(&out, "\n");
    for (int i = 0; i < p->items->len; i++) {
        Item *it = p->items->items[i];
        if (it->kind == I_FUNC) emit_function(xsprintf("@fpl.%s", it->name), it->params, it->type, it->body, NULL);
    }

    Buf mb;
    buf_init(&mb);
    Ctx m = { &mb, 0, 0, "entry", 0 };
    for (int i = 0; i < value_order->len; i++) {
        Item *g = value_order->items[i];
        char *v = gen_expr(&m, NULL, g->init);
        instr(&m, xsprintf("store %s %s, ptr @fpl.val.%s", llty(g->type), v, g->name));
    }
    char *r = fresh(&m);
    instr(&m, xsprintf("%s = call i32 @fpl.main()", r));
    /* a nonzero exit code means a runtime error in this language, so main's value is ignored */
    instr(&m, "ret i32 0");

    buf_printf(&out, "%s", lifted.data);
    buf_printf(&out, "define i32 @main() {\nentry:\n%s}\n", mb.data);
    return out.data;
}
