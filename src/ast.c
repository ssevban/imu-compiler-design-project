#include "ast.h"

#include <stdio.h>
#include <string.h>

Type *type_basic(TypeKind k, Loc loc) {
    Type *t = xmalloc(sizeof(Type));
    t->kind = k;
    t->loc = loc;
    return t;
}

Type *type_fn(Type *ret, List *params, Loc loc) {
    Type *t = type_basic(TY_FN, loc);
    t->ret = ret;
    t->params = params;
    return t;
}

static void type_buf(Buf *b, const Type *t) {
    switch (t->kind) {
    case TY_INT: buf_printf(b, "int"); break;
    case TY_BOOL: buf_printf(b, "bool"); break;
    case TY_ERROR: buf_printf(b, "<error>"); break;
    case TY_FN:
        type_buf(b, t->ret);
        buf_printf(b, "(");
        for (int i = 0; i < t->params->len; i++) {
            if (i) buf_printf(b, ", ");
            type_buf(b, t->params->items[i]);
        }
        buf_printf(b, ")");
        break;
    }
}

char *type_str(const Type *t) {
    Buf b;
    buf_init(&b);
    type_buf(&b, t);
    return b.data;
}

Expr *expr_new(ExprKind k, Loc loc) {
    Expr *e = xmalloc(sizeof(Expr));
    e->kind = k;
    e->loc = loc;
    return e;
}

Stmt *stmt_new(StmtKind k, Loc loc) {
    Stmt *s = xmalloc(sizeof(Stmt));
    s->kind = k;
    s->loc = loc;
    return s;
}

Param *param_new(Type *t, char *name, Loc loc) {
    Param *p = xmalloc(sizeof(Param));
    p->type = t;
    p->name = name;
    p->loc = loc;
    return p;
}

Item *item_func(Type *ret, char *name, List *params, Stmt *body, Loc loc) {
    Item *it = xmalloc(sizeof(Item));
    it->kind = I_FUNC;
    it->type = ret;
    it->name = name;
    it->params = params;
    it->body = body;
    it->loc = loc;
    return it;
}

Item *item_global(Type *t, char *name, Expr *init, Loc loc) {
    Item *it = xmalloc(sizeof(Item));
    it->kind = I_GLOBAL;
    it->type = t;
    it->name = name;
    it->init = init;
    it->loc = loc;
    return it;
}

const char *binop_str(BinOp op) {
    static const char *names[] = {
        "+", "-", "*", "/", "%", "<", "<=", ">", ">=", "==", "!=", "&&", "||",
    };
    return names[op];
}

typedef struct Node {
    char *label;
    List *kids;
} Node;

static Node *node(char *label) {
    Node *n = xmalloc(sizeof(Node));
    n->label = label;
    n->kids = list_new();
    return n;
}

static void add(Node *parent, Node *kid) {
    list_push(parent->kids, kid);
}

static char *params_str(List *params) {
    Buf b;
    buf_init(&b);
    buf_printf(&b, "(");
    for (int i = 0; i < params->len; i++) {
        Param *p = params->items[i];
        buf_printf(&b, "%s%s %s", i ? ", " : "", type_str(p->type), p->name);
    }
    buf_printf(&b, ")");
    return b.data;
}

static Node *tree_stmt(Stmt *s);

static Node *tree_expr(Expr *e) {
    Node *n = NULL;
    switch (e->kind) {
    case E_INT: return node(xsprintf("Int %ld", e->u.ival));
    case E_BOOL: return node(xsprintf("Bool %s", e->u.bval ? "true" : "false"));
    case E_VAR: return node(xsprintf("Var %s", e->u.name));
    case E_UNARY:
        n = node(xsprintf("Unary %s", e->u.unary.op == OP_NEG ? "-" : "!"));
        add(n, tree_expr(e->u.unary.e));
        return n;
    case E_BINARY:
        n = node(xsprintf("Binary %s", binop_str(e->u.binary.op)));
        add(n, tree_expr(e->u.binary.l));
        add(n, tree_expr(e->u.binary.r));
        return n;
    case E_COND:
        n = node(xstrdup("Cond ?:"));
        add(n, tree_expr(e->u.cond.c));
        add(n, tree_expr(e->u.cond.t));
        add(n, tree_expr(e->u.cond.f));
        return n;
    case E_CALL:
        n = node(xstrdup("Call"));
        add(n, tree_expr(e->u.call.fn));
        for (int i = 0; i < e->u.call.args->len; i++) add(n, tree_expr(e->u.call.args->items[i]));
        return n;
    case E_LAMBDA:
        n = node(xsprintf("Lambda %s", params_str(e->u.lambda.params)));
        if (e->u.lambda.body_expr) add(n, tree_expr(e->u.lambda.body_expr));
        else add(n, tree_stmt(e->u.lambda.body_block));
        return n;
    }
    return node(xstrdup("?"));
}

static Node *tree_stmt(Stmt *s) {
    Node *n = NULL;
    switch (s->kind) {
    case S_DECL:
        n = node(xsprintf("Decl %s %s", type_str(s->u.decl.type), s->u.decl.name));
        add(n, tree_expr(s->u.decl.init));
        return n;
    case S_RETURN:
        n = node(xstrdup("Return"));
        add(n, tree_expr(s->u.ret));
        return n;
    case S_IF:
        n = node(xstrdup("If"));
        add(n, tree_expr(s->u.if_.c));
        add(n, tree_stmt(s->u.if_.then_b));
        if (s->u.if_.else_b) {
            Node *el = node(xstrdup("Else"));
            add(el, tree_stmt(s->u.if_.else_b));
            add(n, el);
        }
        return n;
    case S_BLOCK:
        n = node(xstrdup("Block"));
        for (int i = 0; i < s->u.block->len; i++) add(n, tree_stmt(s->u.block->items[i]));
        return n;
    case S_EXPR:
        n = node(xstrdup("ExprStmt"));
        add(n, tree_expr(s->u.expr));
        return n;
    }
    return node(xstrdup("?"));
}

static Node *tree_program(Program *p) {
    Node *root = node(xstrdup("Program"));
    for (int i = 0; i < p->items->len; i++) {
        Item *it = p->items->items[i];
        if (it->kind == I_FUNC) {
            Node *n = node(xsprintf("Function %s %s%s", type_str(it->type), it->name, params_str(it->params)));
            add(n, tree_stmt(it->body));
            add(root, n);
        } else {
            Node *n = node(xsprintf("Global %s %s", type_str(it->type), it->name));
            add(n, tree_expr(it->init));
            add(root, n);
        }
    }
    return root;
}

static void print_node(Node *n, const char *prefix, int last, int is_root) {
    if (is_root) printf("%s\n", n->label);
    else printf("%s%s%s\n", prefix, last ? "└── " : "├── ", n->label);
    char *next = is_root ? xstrdup("") : xsprintf("%s%s", prefix, last ? "    " : "│   ");
    for (int i = 0; i < n->kids->len; i++)
        print_node(n->kids->items[i], next, i == n->kids->len - 1, 0);
}

void ast_print(Program *p) {
    print_node(tree_program(p), "", 1, 1);
}

static int dot_node(Node *n, Buf *out, int *next_id) {
    int id = (*next_id)++;
    buf_printf(out, "  n%d [label=\"", id);
    for (const char *c = n->label; *c; c++) {
        if (*c == '"' || *c == '\\') buf_printf(out, "\\");
        buf_printf(out, "%c", *c);
    }
    buf_printf(out, "\"];\n");
    for (int i = 0; i < n->kids->len; i++) {
        int kid = dot_node(n->kids->items[i], out, next_id);
        buf_printf(out, "  n%d -> n%d;\n", id, kid);
    }
    return id;
}

void ast_print_dot(Program *p, Buf *out) {
    int next_id = 0;
    buf_printf(out, "digraph AST {\n  node [shape=box, fontname=\"Helvetica\"];\n");
    dot_node(tree_program(p), out, &next_id);
    buf_printf(out, "}\n");
}
