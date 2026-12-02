# SlimC Compiler (front-end: léxico, sintáctico, semántico)

Requisitos: `flex`, `bison`, `gcc`, `make`.

    make            # genera el ejecutable ./slimc
    ./slimc correcto.c   # debe terminar en ACCEPT
    ./slimc errores.c    # reporta todos los errores sin abortar
    make clean

Archivos: `lexer.l`, `parser.y`, `tabla_simbolos.h/.c`, `correcto.c`, `errores.c`.

Integrantes: (escribir nombres completos)
