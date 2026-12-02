#ifndef TABLA_SIMBOLOS_H
#define TABLA_SIMBOLOS_H

/* Tipos de dato del lenguaje SlimC */
#define TIPO_ERR    -1   /* tipo desconocido por error previo (evita errores en cascada) */
#define TIPO_INT     0
#define TIPO_DOUBLE  1
#define TIPO_STR     2   /* literal de cadena (solo válido como argumento de printf) */

#define MAX_PARAMS 16
#define MAX_ARGS   16

typedef enum { CL_VAR, CL_CONST, CL_MACRO, CL_PARAM, CL_FUNC } Clase;

typedef struct Simbolo {
    char nombre[64];
    Clase clase;
    int tipo;                  /* tipo de dato (o tipo de retorno si es función) */
    char ambito[64];           /* "global" o nombre de la función */
    int aridad;                /* nº de parámetros (-1 = variádica, p. ej. printf) */
    int es_const;              /* 1 si es const o macro */
    int ptipos[MAX_PARAMS];    /* tipos de los parámetros (funciones) */
    int linea;                 /* línea de declaración */
    struct Simbolo *sig;
} Simbolo;

/* Lista de tipos de argumentos de una llamada */
typedef struct { int n; int tipos[MAX_ARGS]; } ListaArgs;

Simbolo *ts_buscar_en(const char *nombre, const char *ambito);   /* solo en un ámbito */
Simbolo *ts_buscar(const char *nombre, const char *ambito);      /* ámbito local y luego global */
Simbolo *ts_insertar(const char *nombre, Clase clase, int tipo, const char *ambito,
                     int aridad, int es_const, int linea);
void ts_imprimir(void);
const char *tipo_str(int t);

/* Contadores y reporte de errores */
extern int err_lexicos, err_sintacticos, err_semanticos;
void error_lexico(int linea, const char *fmt, ...);
void error_sintactico(int linea, const char *fmt, ...);
void error_semantico(int linea, const char *fmt, ...);
void imprimir_resumen(void);   /* devuelve nada; imprime ACCEPT / REJECT */

#endif
