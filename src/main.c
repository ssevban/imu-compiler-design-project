#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "ast.h"
#include "diag.h"
#include "codegen.h"
#include "interp.h"
#include "typecheck.h"

extern FILE *yyin;
extern Program *parse_result;
int yyparse(void);

typedef enum { M_NONE, M_AST, M_DOT, M_PNG, M_CHECK, M_LL, M_INTERP } Mode;

static const char *input;
static int json_diagnostics;

static void usage(void) {
    fprintf(stderr,
            "usage: fplc <file> (--emit-ast | --emit-dot | --emit-png | --check | --emit-ll | --interp) [--diagnostics=text|json] [-o out]\n");
    exit(1);
}

static void fail_with_diagnostics(void) {
    if (json_diagnostics) diag_print_json(input);
    else diag_print(input);
    exit(1);
}

static void write_output(const char *out, const char *data, size_t len) {
    FILE *f = out ? fopen(out, "w") : stdout;
    if (!f) {
        fprintf(stderr, "fplc: cannot write '%s'\n", out);
        exit(1);
    }
    fwrite(data, 1, len, f);
    if (out) fclose(f);
}

static void render_png(Buf *dot, const char *out) {
    const char *png = out ? out : "ast.png";
    char tmp[] = "/tmp/fplc-ast-XXXXXX";
    int fd = mkstemp(tmp);
    if (fd < 0) {
        fprintf(stderr, "fplc: cannot create temporary file\n");
        exit(1);
    }
    FILE *f = fdopen(fd, "w");
    fwrite(dot->data, 1, dot->len, f);
    fclose(f);
    char *cmd = xsprintf("dot -Tpng '%s' -o '%s'", tmp, png);
    int rc = system(cmd);
    remove(tmp);
    if (rc != 0) {
        fprintf(stderr, "fplc: graphviz 'dot' failed (is graphviz installed?)\n");
        exit(1);
    }
    fprintf(stderr, "wrote %s\n", png);
}

int main(int argc, char **argv) {
    Mode mode = M_NONE;
    const char *out = NULL;
    for (int i = 1; i < argc; i++) {
        const char *a = argv[i];
        if (!strcmp(a, "--emit-ast")) mode = M_AST;
        else if (!strcmp(a, "--emit-dot")) mode = M_DOT;
        else if (!strcmp(a, "--emit-png")) mode = M_PNG;
        else if (!strcmp(a, "--check")) mode = M_CHECK;
        else if (!strcmp(a, "--emit-ll")) mode = M_LL;
        else if (!strcmp(a, "--interp")) mode = M_INTERP;
        else if (!strcmp(a, "--diagnostics=json")) json_diagnostics = 1;
        else if (!strcmp(a, "--diagnostics=text")) json_diagnostics = 0;
        else if (!strcmp(a, "-o") && i + 1 < argc) out = argv[++i];
        else if (a[0] == '-') usage();
        else if (!input) input = a;
        else usage();
    }
    if (!input || mode == M_NONE) usage();

    yyin = fopen(input, "r");
    if (!yyin) {
        fprintf(stderr, "fplc: cannot open '%s'\n", input);
        return 1;
    }
    yyparse();
    fclose(yyin);
    if (diag_count() > 0 || !parse_result) fail_with_diagnostics();
    Program *prog = parse_result;

    if (mode == M_AST) {
        ast_print(prog);
        return 0;
    }
    if (mode == M_DOT || mode == M_PNG) {
        Buf dot;
        buf_init(&dot);
        ast_print_dot(prog, &dot);
        if (mode == M_DOT) write_output(out, dot.data, dot.len);
        else render_png(&dot, out);
        return 0;
    }

    List *order = typecheck(prog);
    if (diag_count() > 0) fail_with_diagnostics();
    if (mode == M_CHECK) return 0;

    if (mode == M_LL) {
        char *ll = codegen(prog, order);
        write_output(out, ll, strlen(ll));
        return 0;
    }

    return interp(prog, order);
}
