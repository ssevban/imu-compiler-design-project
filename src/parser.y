%code {
#include <stdio.h>
#include <string.h>

#include "ast.h"

int yylex(void);
void yyerror(const char *msg);
extern char lex_text[64];
extern int tokens_after_lex_error;

Program *parse_result;

static Loc L(YYLTYPE p) {
    Loc l = { p.first_line, p.first_column };
    return l;
}

#define MAX_DEPTH 1000

/* later passes recurse over the tree, so a bounded depth keeps them from overflowing the C stack */
static Expr *nest(Expr *e, Expr *kid) {
    if (kid && kid->depth + 1 > e->depth) e->depth = kid->depth + 1;
    if (e->depth == MAX_DEPTH)
        diag_error(e->loc, "expression is nested too deeply (more than %d levels)", MAX_DEPTH);
    return e;
}

static Expr *binary(BinOp op, Expr *l, Expr *r, YYLTYPE p) {
    Expr *e = expr_new(E_BINARY, L(p));
    e->u.binary.op = op;
    e->u.binary.l = l;
    e->u.binary.r = r;
    return nest(nest(e, l), r);
}

static int is_cmp(Expr *e, BinOp lo, BinOp hi) {
    return e->kind == E_BINARY && !e->parens && e->u.binary.op >= lo && e->u.binary.op <= hi;
}

/* the grammar is left-recursive here only to give chained comparisons a clear message */
static Expr *compare(BinOp op, Expr *l, Expr *r, YYLTYPE p) {
    if ((op <= OP_GE && is_cmp(l, OP_LT, OP_GE)) || (op >= OP_EQ && is_cmp(l, OP_EQ, OP_NE)))
        diag_error(L(p), "comparison operators cannot be chained, write 'a < b && b < c'");
    return binary(op, l, r, p);
}

static Expr *unary(UnOp op, Expr *x, YYLTYPE p) {
    Expr *e = expr_new(E_UNARY, L(p));
    e->u.unary.op = op;
    e->u.unary.e = x;
    return nest(e, x);
}

static int lambda_count;
}

%code requires {
#include "ast.h"
}

%locations
%define parse.error custom

%union {
    long ival;
    char *str;
    Type *type;
    List *list;
    Expr *expr;
    Stmt *stmt;
    Item *item;
    Param *param;
}

%token KW_INT "int" KW_BOOL "bool" KW_TRUE "true" KW_FALSE "false"
%token KW_IF "if" KW_ELSE "else" KW_RETURN "return"
%token <ival> INTLIT "integer"
%token <str> IDENT "identifier"
%token ARROW "=>" LE "<=" GE ">=" EQEQ "==" NEQ "!=" ANDAND "&&" OROR "||"
%token PLUS "+" MINUS "-" STAR "*" SLASH "/" PERCENT "%" LT "<" GT ">" BANG "!"
%token ASSIGN "=" QUESTION "?" COLON ":" COMMA "," SEMI ";"
%token LPAREN "(" RPAREN ")" LBRACE "{" RBRACE "}"

%type <type> type
%type <list> items type_list type_list_ne params param_list stmts args arg_list
%type <item> item
%type <param> param
%type <stmt> block stmt if_stmt
%type <expr> expr cond or_expr and_expr eq_expr rel_expr add_expr mul_expr unary postfix primary lambda

%%

program
    : items                                 { parse_result = xmalloc(sizeof(Program)); parse_result->items = $1; }
    ;

items
    : %empty                                { $$ = list_new(); }
    | items item                            { $$ = $1; if ($2) list_push($$, $2); }
    ;

item
    : type IDENT "(" params ")" block       { $$ = item_func($1, $2, $4, $6, L(@2)); }
    | type IDENT "=" expr ";"               { $$ = item_global($1, $2, $4, L(@2)); }
    | type IDENT "(" error ")" block        { $$ = item_func($1, $2, list_new(), $6, L(@2)); yyerrok; }
    | error "}"                             { $$ = NULL; }
    | error ";"                             { $$ = NULL; yyerrok; }
    | error                                 { $$ = NULL; }
    ;

type
    : "int"                                 { $$ = type_basic(TY_INT, L(@1)); }
    | "bool"                                { $$ = type_basic(TY_BOOL, L(@1)); }
    | type "(" type_list ")"                { $$ = type_fn($1, $3, L(@1)); }
    ;

type_list
    : %empty                                { $$ = list_new(); }
    | type_list_ne                          { $$ = $1; }
    ;

type_list_ne
    : type                                  { $$ = list_new(); list_push($$, $1); }
    | type_list_ne "," type                 { $$ = $1; list_push($$, $3); }
    ;

params
    : %empty                                { $$ = list_new(); }
    | param_list                            { $$ = $1; }
    ;

param_list
    : param                                 { $$ = list_new(); list_push($$, $1); }
    | param_list "," param                  { $$ = $1; list_push($$, $3); }
    ;

param
    : type IDENT                            { $$ = param_new($1, $2, L(@2)); }
    ;

block
    : "{" stmts "}"                         { $$ = stmt_new(S_BLOCK, L(@1)); $$->u.block = $2; }
    | "{" stmts error "}"                   { $$ = stmt_new(S_BLOCK, L(@1)); $$->u.block = $2; yyerrok; }
    ;

stmts
    : %empty                                { $$ = list_new(); }
    | stmts stmt                            { $$ = $1; if ($2) list_push($$, $2); }
    ;

stmt
    : type IDENT "=" expr ";"               { $$ = stmt_new(S_DECL, L(@2)); $$->u.decl.type = $1; $$->u.decl.name = $2; $$->u.decl.init = $4; }
    | "return" expr ";"                     { $$ = stmt_new(S_RETURN, L(@1)); $$->u.ret = $2; }
    | if_stmt                               { $$ = $1; }
    | block                                 { $$ = $1; }
    | expr ";"                              { $$ = stmt_new(S_EXPR, L(@1)); $$->u.expr = $1; }
    | IDENT "=" expr ";"                    { $$ = NULL; diag_error(L(@2), "cannot assign to '%s': variables are immutable, declare a new variable instead", $1); }
    | error ";"                           { $$ = NULL; yyerrok; }
    ;

if_stmt
    : "if" "(" expr ")" block               { $$ = stmt_new(S_IF, L(@1)); $$->u.if_.c = $3; $$->u.if_.then_b = $5; $$->u.if_.else_b = NULL; }
    | "if" "(" expr ")" block "else" block  { $$ = stmt_new(S_IF, L(@1)); $$->u.if_.c = $3; $$->u.if_.then_b = $5; $$->u.if_.else_b = $7; }
    | "if" "(" expr ")" block "else" if_stmt { $$ = stmt_new(S_IF, L(@1)); $$->u.if_.c = $3; $$->u.if_.then_b = $5; $$->u.if_.else_b = $7; }
    | "if" "(" error ")" block              { $$ = stmt_new(S_IF, L(@1)); $$->u.if_.c = expr_new(E_BOOL, L(@1)); $$->u.if_.then_b = $5; $$->u.if_.else_b = NULL; yyerrok; }
    ;

expr
    : cond                                  { $$ = $1; }
    | lambda                                { $$ = $1; }
    ;

lambda
    : "(" params ")" "=>" expr              { $$ = expr_new(E_LAMBDA, L(@1)); $$->u.lambda.params = $2; $$->u.lambda.body_expr = $5; $$->u.lambda.id = ++lambda_count; nest($$, $5); }
    | "(" params ")" "=>" block             { $$ = expr_new(E_LAMBDA, L(@1)); $$->u.lambda.params = $2; $$->u.lambda.body_block = $5; $$->u.lambda.id = ++lambda_count; }
    ;

cond
    : or_expr                               { $$ = $1; }
    | or_expr "?" expr ":" cond             { $$ = expr_new(E_COND, L(@2)); $$->u.cond.c = $1; $$->u.cond.t = $3; $$->u.cond.f = $5; nest(nest(nest($$, $1), $3), $5); }
    ;

or_expr
    : and_expr                              { $$ = $1; }
    | or_expr "||" and_expr                 { $$ = binary(OP_OR, $1, $3, @2); }
    ;

and_expr
    : eq_expr                               { $$ = $1; }
    | and_expr "&&" eq_expr                 { $$ = binary(OP_AND, $1, $3, @2); }
    ;

eq_expr
    : rel_expr                              { $$ = $1; }
    | eq_expr "==" rel_expr                 { $$ = compare(OP_EQ, $1, $3, @2); }
    | eq_expr "!=" rel_expr                 { $$ = compare(OP_NE, $1, $3, @2); }
    ;

rel_expr
    : add_expr                              { $$ = $1; }
    | rel_expr "<" add_expr                 { $$ = compare(OP_LT, $1, $3, @2); }
    | rel_expr "<=" add_expr                { $$ = compare(OP_LE, $1, $3, @2); }
    | rel_expr ">" add_expr                 { $$ = compare(OP_GT, $1, $3, @2); }
    | rel_expr ">=" add_expr                { $$ = compare(OP_GE, $1, $3, @2); }
    ;

add_expr
    : mul_expr                              { $$ = $1; }
    | add_expr "+" mul_expr                 { $$ = binary(OP_ADD, $1, $3, @2); }
    | add_expr "-" mul_expr                 { $$ = binary(OP_SUB, $1, $3, @2); }
    ;

mul_expr
    : unary                                 { $$ = $1; }
    | mul_expr "*" unary                    { $$ = binary(OP_MUL, $1, $3, @2); }
    | mul_expr "/" unary                    { $$ = binary(OP_DIV, $1, $3, @2); }
    | mul_expr "%" unary                    { $$ = binary(OP_MOD, $1, $3, @2); }
    ;

unary
    : postfix                               { $$ = $1; }
    | "-" unary                             { $$ = unary(OP_NEG, $2, @1); }
    | "!" unary                             { $$ = unary(OP_NOT, $2, @1); }
    ;

postfix
    : primary                               { $$ = $1; }
    | postfix "(" args ")"                  { $$ = expr_new(E_CALL, L(@1)); $$->u.call.fn = $1; $$->u.call.args = $3; nest($$, $1); for (int i = 0; i < $3->len; i++) nest($$, $3->items[i]); }
    ;

args
    : %empty                                { $$ = list_new(); }
    | arg_list                              { $$ = $1; }
    ;

arg_list
    : expr                                  { $$ = list_new(); list_push($$, $1); }
    | arg_list "," expr                     { $$ = $1; list_push($$, $3); }
    ;

primary
    : INTLIT                                { $$ = expr_new(E_INT, L(@1)); $$->u.ival = $1; }
    | "true"                                { $$ = expr_new(E_BOOL, L(@1)); $$->u.bval = 1; }
    | "false"                               { $$ = expr_new(E_BOOL, L(@1)); $$->u.bval = 0; }
    | IDENT                                 { $$ = expr_new(E_VAR, L(@1)); $$->u.name = $1; }
    | "(" expr ")"                          { $$ = $2; $$->parens = 1; }
    ;

%%

static const char *symbol_text(yysymbol_kind_t sym) {
    static char buf[64];
    if (sym == YYSYMBOL_YYEOF || sym == YYSYMBOL_IDENT || sym == YYSYMBOL_INTLIT)
        return yysymbol_name(sym);
    snprintf(buf, sizeof buf, "'%s'", yysymbol_name(sym));
    return buf;
}

static int yyreport_syntax_error(const yypcontext_t *ctx) {
    YYLTYPE *p = yypcontext_location(ctx);
    Loc loc = { p->first_line, p->first_column };
    /* a skipped bad character usually leaves a syntax error behind it: report only the first */
    if (tokens_after_lex_error == 1) return 0;
    yysymbol_kind_t expected[4];
    int n = yypcontext_expected_tokens(ctx, expected, 4);
    char hint[160] = "";
    if (n > 0 && n <= 3) {
        size_t len = 0;
        len += (size_t)snprintf(hint + len, sizeof hint - len, ", expected ");
        for (int i = 0; i < n; i++) {
            const char *sep = i == 0 ? "" : (i == n - 1 ? " or " : ", ");
            len += (size_t)snprintf(hint + len, sizeof hint - len, "%s%s", sep, symbol_text(expected[i]));
        }
    }
    if (yypcontext_token(ctx) == YYSYMBOL_YYEOF)
        diag_error(loc, "syntax error: unexpected end of input%s", hint);
    else
        diag_error(loc, "syntax error near '%s'%s", lex_text, hint);
    return 0;
}

/* with parse.error custom, Bison calls yyerror only when its stack is exhausted */
void yyerror(const char *msg) {
    Loc loc = { yylloc.first_line, yylloc.first_column };
    if (!strcmp(msg, "memory exhausted")) diag_error(loc, "program is nested too deeply");
    else diag_error(loc, "%s", msg);
}
