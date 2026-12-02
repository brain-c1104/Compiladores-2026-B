%code requires {
#include "tabla_simbolos.h"
}

%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "tabla_simbolos.h"

int  yylex(void);
void yyerror(const char *s);
extern FILE *yyin;

/* ---------- Estado semántico ---------- */
static char ambito[64] = "global";      /* ámbito actual */
static const char *cond_ctx = NULL;     /* "if" / "while" mientras se analiza una condición */
static int ret_actual = TIPO_INT;       /* tipo de retorno de la función en curso */

/* parámetros pendientes de la función que se está declarando */
static int  pcount = 0;
static char pnombre[MAX_PARAMS][64];
static int  ptipo[MAX_PARAMS];
static int  plinea[MAX_PARAMS];

static int es_num(int t) { return t == TIPO_INT || t == TIPO_DOUBLE; }

static ListaArgs *nueva_lista(void) { return calloc(1, sizeof(ListaArgs)); }
static void args_add(ListaArgs *l, int t) { if (l->n < MAX_ARGS) l->tipos[l->n] = t; l->n++; }

/* ---------- Acciones semánticas ---------- */
static void incluir_libreria(const char *lib) {
    if (strcmp(lib, "stdio.h") == 0 && !ts_buscar_en("printf", "global"))
        ts_insertar("printf", CL_FUNC, TIPO_INT, "global", -1, 0, 0);
}

static void definir_macro(const char *n, int tipo, int linea) {
    Simbolo *s = ts_buscar_en(n, "global");
    if (s) {
        if (s->clase == CL_MACRO) error_semantico(linea, "macro '%s' ya definida.", n);
        else error_semantico(linea, "símbolo '%s' ya declarado en el ámbito 'global'.", n);
        return;
    }
    ts_insertar(n, CL_MACRO, tipo, "global", 0, 1, linea);
}

static void declarar(const char *n, Clase c, int tipo, int es_const, int linea) {
    if (ts_buscar_en(n, ambito)) {
        error_semantico(linea, "símbolo '%s' ya declarado en el ámbito '%s'.", n, ambito);
        return;
    }
    ts_insertar(n, c, tipo, ambito, 0, es_const, linea);
}

static void chequear_asig(const char *n, int dest, int src, const char *que, int linea) {
    if (src == TIPO_ERR || dest == TIPO_ERR) return;
    if (src == TIPO_STR || (dest == TIPO_INT && src == TIPO_DOUBLE))
        error_semantico(linea, "tipo incompatible en la %s de '%s' (se esperaba '%s', se recibió '%s').",
                        que, n, tipo_str(dest), tipo_str(src));
}

static void asignar(const char *n, int t, int linea) {
    Simbolo *s = ts_buscar(n, ambito);
    if (!s) { error_semantico(linea, "variable '%s' no declarada en el ámbito actual.", n); return; }
    if (s->clase == CL_CONST || s->clase == CL_MACRO) {
        error_semantico(linea, "no se puede asignar un valor a la constante '%s'.", n); return;
    }
    if (s->clase == CL_FUNC) {
        error_semantico(linea, "'%s' es una función; no se le puede asignar un valor.", n); return;
    }
    chequear_asig(n, s->tipo, t, "asignación", linea);
}

static int usar_variable(const char *n, int linea) {
    Simbolo *s = ts_buscar(n, ambito);
    if (!s) {
        if (cond_ctx) error_semantico(linea, "variable '%s' no declarada en condición '%s'.", n, cond_ctx);
        else          error_semantico(linea, "variable '%s' no declarada en el ámbito actual.", n);
        return TIPO_ERR;
    }
    if (s->clase == CL_FUNC) {
        error_semantico(linea, "'%s' es una función y se usa como variable.", n);
        return TIPO_ERR;
    }
    return s->tipo;
}

static int llamar(const char *n, ListaArgs *a, int linea) {
    Simbolo *f = ts_buscar_en(n, "global");
    if (!f || f->clase != CL_FUNC) {
        Simbolo *otro = ts_buscar(n, ambito);
        if (otro && otro->clase != CL_FUNC) error_semantico(linea, "'%s' no es una función.", n);
        else error_semantico(linea, "función '%s' no declarada.", n);
        return TIPO_ERR;
    }
    if (f->aridad < 0) return f->tipo;                    /* printf: variádica */
    if (a->n != f->aridad) {
        error_semantico(linea, "la función '%s' espera %d argumento(s), pero recibió %d.", n, f->aridad, a->n);
        return f->tipo;
    }
    for (int i = 0; i < a->n && i < MAX_ARGS; i++) {
        int t = a->tipos[i];
        if (t == TIPO_ERR) continue;
        if (t == TIPO_STR || (f->ptipos[i] == TIPO_INT && t == TIPO_DOUBLE))
            error_semantico(linea, "tipo incompatible en argumento %d de '%s' (se esperaba '%s', se recibió '%s').",
                            i + 1, n, tipo_str(f->ptipos[i]), tipo_str(t));
    }
    return f->tipo;
}

static int tipo_aritm(int a, int b, int linea, const char *op) {
    if (a == TIPO_ERR || b == TIPO_ERR) return TIPO_ERR;
    if (!es_num(a) || !es_num(b)) {
        error_semantico(linea, "operando no numérico en la operación '%s'.", op);
        return TIPO_ERR;
    }
    return (a == TIPO_DOUBLE || b == TIPO_DOUBLE) ? TIPO_DOUBLE : TIPO_INT;
}

static int tipo_relac(int a, int b, int linea, const char *op) {
    if (a == TIPO_ERR || b == TIPO_ERR) return TIPO_ERR;
    if (!es_num(a) || !es_num(b)) {
        error_semantico(linea, "operando no numérico en la operación '%s'.", op);
        return TIPO_ERR;
    }
    return TIPO_INT;
}

static void verificar_cond(int t, const char *kw, int linea) {
    if (t == TIPO_STR)
        error_semantico(linea, "la condición de '%s' debe ser numérica (int o double).", kw);
}

static void iniciar_funcion(const char *n, int tipo, int linea) {
    if (ts_buscar_en(n, "global"))
        error_semantico(linea, "símbolo '%s' ya declarado en el ámbito 'global'.", n);
    else {
        Simbolo *f = ts_insertar(n, CL_FUNC, tipo, "global", pcount, 0, linea);
        for (int i = 0; i < pcount; i++) f->ptipos[i] = ptipo[i];
    }
    strncpy(ambito, n, 63);
    ret_actual = tipo;
    for (int i = 0; i < pcount; i++) {
        if (ts_buscar_en(pnombre[i], ambito))
            error_semantico(plinea[i], "parámetro '%s' duplicado en la función '%s'.", pnombre[i], n);
        else ts_insertar(pnombre[i], CL_PARAM, ptipo[i], ambito, 0, 0, plinea[i]);
    }
}

static void cerrar_funcion(void) { strcpy(ambito, "global"); }

static void verificar_retorno(int t, int linea) {
    if (t == TIPO_ERR) return;
    if (t == TIPO_STR || (ret_actual == TIPO_INT && t == TIPO_DOUBLE))
        error_semantico(linea, "tipo de retorno incompatible en la función '%s' (se esperaba '%s', se recibió '%s').",
                        ambito, tipo_str(ret_actual), tipo_str(t));
}
%}

%define parse.error verbose
%locations

%union {
    int ival;
    double dval;
    char *str;
    int tipo;
    ListaArgs *args;
}

%token <str>  ID INCLUDE_LIB STRING_LIT
%token <ival> INT_LIT
%token <dval> DOUBLE_LIT
%token KW_INT "'int'" KW_DOUBLE "'double'" CONST "'const'" MAIN "'main'" RETURN "'return'"
%token IF "'if'" ELSE "'else'" WHILE "'while'" DEFINE "'#define'"
%token EQ "'=='" NE "'!='" LE "'<='" GE "'>='" AND "'&&'" OR "'||'"

%type <tipo> tipo expr
%type <str>  fname
%type <args> args_opt args

%precedence LOWER_THAN_ELSE
%precedence ELSE
%left OR
%left AND
%left EQ NE
%left '<' '>' LE GE
%left '+' '-'
%left '*' '/'
%precedence UMINUS

%%

/* ============ Programa ============ */
programa
    : lista_items
    ;

lista_items
    : /* vacío */
    | lista_items item
    ;

item
    : INCLUDE_LIB                      { incluir_libreria($1); }
    | define
    | decl_const
    | funcion
    | error ';'                        { cond_ctx = NULL; yyerrok; }
    ;

/* ---- #define ---- */
define
    : DEFINE ID INT_LIT                { definir_macro($2, TIPO_INT,    @2.first_line); }
    | DEFINE ID DOUBLE_LIT             { definir_macro($2, TIPO_DOUBLE, @2.first_line); }
    | DEFINE ID STRING_LIT             { definir_macro($2, TIPO_STR,    @2.first_line); }
    ;

tipo
    : KW_INT                           { $$ = TIPO_INT; }
    | KW_DOUBLE                        { $$ = TIPO_DOUBLE; }
    ;

/* ---- const tipada (global o local) ---- */
decl_const
    : CONST tipo ID '=' expr ';'       { chequear_asig($3, $2, $5, "inicialización", @3.first_line);
                                         declarar($3, CL_CONST, $2, 1, @3.first_line); }
    | CONST tipo ID ';'                { error_semantico(@3.first_line, "la constante '%s' debe inicializarse.", $3);
                                         declarar($3, CL_CONST, $2, 1, @3.first_line); }
    ;

/* ---- Funciones ---- */
fname
    : ID                               { $$ = $1; }
    | MAIN                             { $$ = strdup("main"); }
    ;

funcion
    : tipo fname '(' { pcount = 0; } params_opt ')'
                     { iniciar_funcion($2, $1, @2.first_line); }
      bloque         { cerrar_funcion(); }
    ;

params_opt
    : /* vacío */
    | params
    ;

params
    : param
    | params ',' param
    ;

param
    : tipo ID                          { if (pcount < MAX_PARAMS) {
                                             strncpy(pnombre[pcount], $2, 63);
                                             ptipo[pcount]  = $1;
                                             plinea[pcount] = @2.first_line;
                                         }
                                         pcount++; }
    ;

/* ---- Sentencias ---- */
bloque
    : '{' lista_sent '}'
    ;

lista_sent
    : /* vacío */
    | lista_sent sentencia
    ;

sentencia
    : decl_var
    | decl_const
    | asignacion
    | expr ';'
    | RETURN expr ';'                  { verificar_retorno($2, @1.first_line); }
    | RETURN ';'                       { error_semantico(@1.first_line,
                                            "'return' sin valor en la función '%s' (se esperaba '%s').",
                                            ambito, tipo_str(ret_actual)); }
    | if_stmt
    | while_stmt
    | bloque
    | ';'
    | error ';'                        { cond_ctx = NULL; yyerrok; }
    ;

decl_var
    : tipo ID ';'                      { declarar($2, CL_VAR, $1, 0, @2.first_line); }
    | tipo ID '=' expr ';'             { chequear_asig($2, $1, $4, "inicialización", @2.first_line);
                                         declarar($2, CL_VAR, $1, 0, @2.first_line); }
    ;

asignacion
    : ID '=' expr ';'                  { asignar($1, $3, @1.first_line); }
    ;

/* ---- Selectiva: if / if-else ---- */
if_head
    : IF '(' { cond_ctx = "if"; } expr ')'
                                       { cond_ctx = NULL; verificar_cond($4, "if", @1.first_line); }
    | IF '(' error ')'                 { cond_ctx = NULL; yyerrok; }
    ;

if_stmt
    : if_head sentencia %prec LOWER_THAN_ELSE
    | if_head sentencia ELSE sentencia
    ;

/* ---- Iterativa: while ---- */
while_head
    : WHILE '(' { cond_ctx = "while"; } expr ')'
                                       { cond_ctx = NULL; verificar_cond($4, "while", @1.first_line); }
    | WHILE '(' error ')'              { cond_ctx = NULL; yyerrok; }
    ;

while_stmt
    : while_head sentencia
    ;

/* ---- Expresiones ---- */
expr
    : INT_LIT                          { $$ = TIPO_INT; }
    | DOUBLE_LIT                       { $$ = TIPO_DOUBLE; }
    | STRING_LIT                       { $$ = TIPO_STR; }
    | ID                               { $$ = usar_variable($1, @1.first_line); }
    | ID '(' args_opt ')'              { $$ = llamar($1, $3, @1.first_line); free($3); }
    | '(' expr ')'                     { $$ = $2; }
    | '-' expr %prec UMINUS            { $$ = (es_num($2) || $2 == TIPO_ERR) ? $2 : TIPO_ERR;
                                         if (!es_num($2) && $2 != TIPO_ERR)
                                             error_semantico(@1.first_line, "operando no numérico en '-' unario."); }
    | '!' expr %prec UMINUS            { $$ = ($2 == TIPO_ERR) ? TIPO_ERR : TIPO_INT; }
    | expr '+' expr                    { $$ = tipo_aritm($1, $3, @2.first_line, "+"); }
    | expr '-' expr                    { $$ = tipo_aritm($1, $3, @2.first_line, "-"); }
    | expr '*' expr                    { $$ = tipo_aritm($1, $3, @2.first_line, "*"); }
    | expr '/' expr                    { $$ = tipo_aritm($1, $3, @2.first_line, "/"); }
    | expr '<' expr                    { $$ = tipo_relac($1, $3, @2.first_line, "<"); }
    | expr '>' expr                    { $$ = tipo_relac($1, $3, @2.first_line, ">"); }
    | expr LE expr                     { $$ = tipo_relac($1, $3, @2.first_line, "<="); }
    | expr GE expr                     { $$ = tipo_relac($1, $3, @2.first_line, ">="); }
    | expr EQ expr                     { $$ = tipo_relac($1, $3, @2.first_line, "=="); }
    | expr NE expr                     { $$ = tipo_relac($1, $3, @2.first_line, "!="); }
    | expr AND expr                    { $$ = tipo_relac($1, $3, @2.first_line, "&&"); }
    | expr OR expr                     { $$ = tipo_relac($1, $3, @2.first_line, "||"); }
    ;

args_opt
    : /* vacío */                      { $$ = nueva_lista(); }
    | args                             { $$ = $1; }
    ;

args
    : expr                             { $$ = nueva_lista(); args_add($$, $1); }
    | args ',' expr                    { args_add($1, $3); $$ = $1; }
    ;

%%

/* Traduce al español los mensajes estándar de Bison */
static void reemplazar(char *buf, size_t cap, const char *de, const char *a) {
    char *p;
    while ((p = strstr(buf, de)) != NULL) {
        char tmp[512];
        snprintf(tmp, sizeof tmp, "%.*s%s%s", (int)(p - buf), buf, a, p + strlen(de));
        strncpy(buf, tmp, cap - 1); buf[cap - 1] = 0;
    }
}

void yyerror(const char *s) {
    char msg[512];
    strncpy(msg, s, sizeof msg - 1); msg[sizeof msg - 1] = 0;
    reemplazar(msg, sizeof msg, "syntax error, unexpected", "sintaxis inválida, token inesperado");
    reemplazar(msg, sizeof msg, "syntax error", "sintaxis inválida");
    reemplazar(msg, sizeof msg, ", expecting", ", se esperaba");
    reemplazar(msg, sizeof msg, " or ", " o ");
    reemplazar(msg, sizeof msg, "$end", "fin de archivo");
    cond_ctx = NULL;
    error_sintactico(yylloc.first_line, "%s", msg);
}

int main(int argc, char **argv) {
    if (argc > 1) {
        yyin = fopen(argv[1], "r");
        if (!yyin) { perror(argv[1]); return 2; }
    }
    printf("=== SlimC Compiler: análisis léxico, sintáctico y semántico ===\n\n");
    yyparse();
    ts_imprimir();
    imprimir_resumen();
    return (err_lexicos + err_sintacticos + err_semanticos) ? 1 : 0;
}
