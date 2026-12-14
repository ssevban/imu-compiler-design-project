%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "ast.h"
#include "parser.tab.h"

static int line = 1;
static int col = 1;
char lex_text[64];
int tokens_after_lex_error = 1000;
#define YY_DECL static int raw_lex(void)

#define YY_USER_ACTION                                       \
    yylloc.first_line = yylloc.last_line = line;             \
    yylloc.first_column = col;                               \
    yylloc.last_column = col + (int)yyleng - 1;              \
    col += (int)yyleng;                                      \
    snprintf(lex_text, sizeof lex_text, "%s", yytext);

static void lex_error(const char *msg) {
    Loc loc = { yylloc.first_line, yylloc.first_column };
    diag_error(loc, "%s", msg);
    tokens_after_lex_error = 0;
}
%}

%option noyywrap nounput noinput

DIGIT   [0-9]
IDSTART [A-Za-z_]
IDCHAR  [A-Za-z0-9_]

%%

[ \t\r]+                { }
\n                      { line++; col = 1; }
"//"[^\n]*              { }
"```"[^\n]*             { lex_error("markdown code fence is not part of the program, remove the ``` line"); }

"int"                   { return KW_INT; }
"bool"                  { return KW_BOOL; }
"true"                  { return KW_TRUE; }
"false"                 { return KW_FALSE; }
"if"                    { return KW_IF; }
"else"                  { return KW_ELSE; }
"return"                { return KW_RETURN; }

0{DIGIT}+               { lex_error("integer literal cannot have a leading zero"); yylval.ival = 0; return INTLIT; }
{DIGIT}+{IDSTART}{IDCHAR}* { lex_error("identifier cannot start with a digit"); yylval.ival = 0; return INTLIT; }
{DIGIT}+                {
                            long v = yyleng > 10 ? 2147483648L : strtol(yytext, NULL, 10);
                            if (v > 2147483647L) {
                                lex_error("integer literal out of 32-bit range");
                                v = 0;
                            }
                            yylval.ival = v;
                            return INTLIT;
                        }
{IDSTART}{IDCHAR}*      { yylval.str = xstrdup(yytext); return IDENT; }

"=>"                    { return ARROW; }
"<="                    { return LE; }
">="                    { return GE; }
"=="                    { return EQEQ; }
"!="                    { return NEQ; }
"&&"                    { return ANDAND; }
"||"                    { return OROR; }
"+"                     { return PLUS; }
"-"                     { return MINUS; }
"*"                     { return STAR; }
"/"                     { return SLASH; }
"%"                     { return PERCENT; }
"<"                     { return LT; }
">"                     { return GT; }
"!"                     { return BANG; }
"="                     { return ASSIGN; }
"?"                     { return QUESTION; }
":"                     { return COLON; }
","                     { return COMMA; }
";"                     { return SEMI; }
"("                     { return LPAREN; }
")"                     { return RPAREN; }
"{"                     { return LBRACE; }
"}"                     { return RBRACE; }

 /* returning the likely intended token keeps one typo from also causing a syntax error */
"&"                     { lex_error("unexpected '&', did you mean '&&'?"); return ANDAND; }
"|"                     { lex_error("unexpected '|', did you mean '||'?"); return OROR; }

[\x80-\xff][\x80-\xbf]* { lex_error("unexpected non-ASCII character"); }
.                       {
                            char m[48];
                            unsigned char c = (unsigned char)yytext[0];
                            if (c >= 32 && c < 127) snprintf(m, sizeof m, "unexpected character '%c'", c);
                            else snprintf(m, sizeof m, "unexpected character (byte 0x%02x)", c);
                            lex_error(m);
                        }
<<EOF>>                 {
                            yylloc.first_line = yylloc.last_line = line;
                            yylloc.first_column = yylloc.last_column = col;
                            lex_text[0] = 0;
                            return 0;
                        }

%%

int yylex(void) {
    int t = raw_lex();
    tokens_after_lex_error++;
    return t;
}
