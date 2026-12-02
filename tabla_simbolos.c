#include <stdio.h>
#include <stdarg.h>
#include <string.h>
#include "tabla_simbolos.h"

static Simbolo *cabeza = NULL, *cola = NULL;
int err_lexicos = 0, err_sintacticos = 0, err_semanticos = 0;

#include <stdlib.h>

const char *tipo_str(int t) {
    switch (t) {
        case TIPO_INT:    return "int";
        case TIPO_DOUBLE: return "double";
        case TIPO_STR:    return "cadena";
        default:          return "?";
    }
}

Simbolo *ts_buscar_en(const char *nombre, const char *ambito) {
    for (Simbolo *s = cabeza; s; s = s->sig)
        if (strcmp(s->nombre, nombre) == 0 && strcmp(s->ambito, ambito) == 0)
            return s;
    return NULL;
}

Simbolo *ts_buscar(const char *nombre, const char *ambito) {
    Simbolo *s = ts_buscar_en(nombre, ambito);
    return s ? s : ts_buscar_en(nombre, "global");
}

Simbolo *ts_insertar(const char *nombre, Clase clase, int tipo, const char *ambito,
                     int aridad, int es_const, int linea) {
    Simbolo *s = calloc(1, sizeof(Simbolo));
    strncpy(s->nombre, nombre, 63);
    strncpy(s->ambito, ambito, 63);
    s->clase = clase; s->tipo = tipo; s->aridad = aridad;
    s->es_const = es_const; s->linea = linea;
    if (cola) cola->sig = s; else cabeza = s;
    cola = s;
    return s;
}

static const char *clase_str(Clase c) {
    switch (c) {
        case CL_VAR:   return "Variable";
        case CL_CONST: return "Constante";
        case CL_MACRO: return "Macro";
        case CL_PARAM: return "Parámetro";
        case CL_FUNC:  return "Función";
    }
    return "?";
}

void ts_imprimir(void) {
    printf("\n================ TABLA DE SÍMBOLOS ================\n");
    printf("%-14s %-11s %-8s %-12s %s\n", "Nombre", "Clase", "Tipo", "Ámbito", "Aridad/Const");
    printf("---------------------------------------------------------------\n");
    for (Simbolo *s = cabeza; s; s = s->sig) {
        char extra[128];
        if (s->clase == CL_FUNC) {
            if (s->aridad < 0) snprintf(extra, sizeof extra, "aridad variádica");
            else {
                char par[96] = "";
                for (int i = 0; i < s->aridad && i < MAX_PARAMS; i++) {
                    strcat(par, tipo_str(s->ptipos[i]));
                    if (i < s->aridad - 1) strcat(par, ", ");
                }
                snprintf(extra, sizeof extra, "aridad %d (%s)", s->aridad, par);
            }
        } else if (s->es_const) snprintf(extra, sizeof extra, "const");
        else snprintf(extra, sizeof extra, "-");
        printf("%-14s %-11s %-8s %-12s %s\n", s->nombre, clase_str(s->clase),
               tipo_str(s->tipo), s->ambito, extra);
    }
    printf("---------------------------------------------------------------\n");
}

static void reportar(const char *tipo, int linea, const char *fmt, va_list ap) {
    fprintf(stderr, "Error %s en línea %d: ", tipo, linea);
    vfprintf(stderr, fmt, ap);
    fprintf(stderr, "\n");
}

void error_lexico(int linea, const char *fmt, ...) {
    va_list ap; va_start(ap, fmt); reportar("léxico", linea, fmt, ap); va_end(ap);
    err_lexicos++;
}
void error_sintactico(int linea, const char *fmt, ...) {
    va_list ap; va_start(ap, fmt); reportar("sintáctico", linea, fmt, ap); va_end(ap);
    err_sintacticos++;
}
void error_semantico(int linea, const char *fmt, ...) {
    va_list ap; va_start(ap, fmt); reportar("semántico", linea, fmt, ap); va_end(ap);
    err_semanticos++;
}

void imprimir_resumen(void) {
    int total = err_lexicos + err_sintacticos + err_semanticos;
    printf("\n================ RESUMEN ================\n");
    printf("Errores léxicos     : %d\n", err_lexicos);
    printf("Errores sintácticos : %d\n", err_sintacticos);
    printf("Errores semánticos  : %d\n", err_semanticos);
    printf("Total de errores    : %d\n", total);
    if (total == 0) printf("\nResultado: ACCEPT (programa sin errores)\n");
    else            printf("\nResultado: REJECT (%d error(es) detectado(s))\n", total);
}
