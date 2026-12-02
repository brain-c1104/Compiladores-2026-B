CC = gcc
CFLAGS = -Wall -Wno-unused-function -g

slimc: lex.yy.c parser.tab.c tabla_simbolos.c tabla_simbolos.h
	$(CC) $(CFLAGS) -o slimc lex.yy.c parser.tab.c tabla_simbolos.c

parser.tab.c parser.tab.h: parser.y
	bison -d -Wall parser.y

lex.yy.c: lexer.l parser.tab.h
	flex lexer.l

test: slimc
	./slimc correcto.c
	./slimc errores.c

clean:
	rm -f slimc lex.yy.c parser.tab.c parser.tab.h
