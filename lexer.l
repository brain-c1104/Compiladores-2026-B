%option noyywrap yylineno nodefault

%{
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "tabla_simbolos.h"
#include "parser.tab.h"

/* Registra la línea del token. yylineno ya incluye los saltos de línea del lexema. */
#define YY_USER_ACTION { int nl_ = 0; \
    for (int i_ = 0; i_ < yyleng; i_++) if (yytext[i_] == '\n') nl_++; \
    yylloc.first_line = yylineno - nl_; yylloc.last_line = yylineno; \
    yylloc.first_column = yylloc.last_column = 0; }
%}

DIGITO   [0-9]
LETRA    [A-Za-z_]

%%

[ \t\r]+                                  { /* espacios */ }
\n                                        { /* yylineno se actualiza solo */ }

"//".*                                    { /* comentario de una línea */ }
"/*"([^*]|\*+[^*/])*\*+"/"                { /* comentario multilínea (cuenta líneas) */ }
"/*"([^*]|\*+[^*/])*\**                   { error_lexico(yylloc.first_line, "comentario multilínea sin cerrar"); }

"#include"[ \t]*"<"[A-Za-z0-9_./]+">"     { char *p = strchr(yytext, '<') + 1;
                                            yylval.str = strndup(p, strlen(p) - 1);
                                            return INCLUDE_LIB; }
"#include"[^\n]*                          { error_lexico(yylloc.first_line, "directiva #include mal formada (se esperaba <libreria.h>)"); }
"#define"                                 { return DEFINE; }
"#"[A-Za-z]*                              { error_lexico(yylloc.first_line, "directiva de preprocesador desconocida '%s'", yytext); }

"int"                                     { return KW_INT; }
"double"                                  { return KW_DOUBLE; }
"const"                                   { return CONST; }
"main"                                    { return MAIN; }
"return"                                  { return RETURN; }
"if"                                      { return IF; }
"else"                                    { return ELSE; }
"while"                                   { return WHILE; }

{LETRA}({LETRA}|{DIGITO})*                { yylval.str = strdup(yytext); return ID; }
{DIGITO}+"."{DIGITO}+                     { yylval.dval = atof(yytext); return DOUBLE_LIT; }
{DIGITO}+                                 { yylval.ival = atoi(yytext); return INT_LIT; }

\"([^"\\\n]|\\.)*\"                       { yylval.str = strdup(yytext); return STRING_LIT; }
\"([^"\\\n]|\\.)*                         { error_lexico(yylloc.first_line, "cadena sin cerrar"); }

"=="                                      { return EQ; }
"!="                                      { return NE; }
"<="                                      { return LE; }
">="                                      { return GE; }
"&&"                                      { return AND; }
"||"                                      { return OR; }
[-+*/=(){};,<>!]                          { return yytext[0]; }

.                                         { error_lexico(yylloc.first_line, "carácter no reconocido '%s'", yytext); }

%%
