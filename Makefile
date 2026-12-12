# Makefile for sile-lilypond
#
# Usage:
#   make build    generate packages/lilypond/init.lua from init.moon
#   make check    verify that packages/lilypond/init.lua is up to date
#   make demo     compile examples/demo.sil to examples/demo.pdf
#   make clean    remove generated files

SILE_PATH := $(CURDIR)

.PHONY: build check demo clean

build:
	moonc packages/lilypond/init.moon

check:
	moonc packages/lilypond/init.moon
	git diff --exit-code packages/lilypond/init.lua

demo: build
	SILE_PATH="$(SILE_PATH)" sile examples/demo.sil

clean:
	rm -rf tmp-ly examples/demo.pdf
