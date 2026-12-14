BISON ?= /opt/homebrew/opt/bison/bin/bison
FLEX ?= flex
CC ?= cc
CFLAGS ?= -std=c11 -Wall -Wextra -O1 -g
BUILD := build

SRCS := src/main.c src/util.c src/diag.c src/ast.c src/typecheck.c src/codegen.c src/interp.c
OBJS := $(SRCS:src/%.c=$(BUILD)/%.o) $(BUILD)/parser.tab.o $(BUILD)/lex.yy.o

fplc: $(OBJS)
	$(CC) $(CFLAGS) -o $@ $(OBJS)

$(BUILD)/parser.tab.c $(BUILD)/parser.tab.h: src/parser.y | $(BUILD)
	$(BISON) -Wall -Werror -Wno-error=other --defines=$(BUILD)/parser.tab.h -o $(BUILD)/parser.tab.c src/parser.y

$(BUILD)/lex.yy.c: src/lexer.l $(BUILD)/parser.tab.h | $(BUILD)
	$(FLEX) -o $@ src/lexer.l

$(BUILD)/parser.tab.o: $(BUILD)/parser.tab.c
	$(CC) $(CFLAGS) -Isrc -I$(BUILD) -c $< -o $@

$(BUILD)/lex.yy.o: $(BUILD)/lex.yy.c
	$(CC) $(CFLAGS) -Wno-unused-function -Wno-sign-compare -Isrc -I$(BUILD) -c $< -o $@

$(BUILD)/%.o: src/%.c $(wildcard src/*.h) $(BUILD)/parser.tab.h
	$(CC) $(CFLAGS) -Isrc -I$(BUILD) -c $< -o $@

$(BUILD):
	mkdir -p $(BUILD)

clean:
	rm -rf $(BUILD) fplc

.PHONY: clean
