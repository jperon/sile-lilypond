# Makefile for sile-lilypond
#
# Usage:
#   make build           generate packages/lilypond/init.lua from init.moon
#   make check           verify that packages/lilypond/init.lua is up to date
#   make test            run the fast unit test suite (no LilyPond, no SILE)
#   make test-integration compile examples/demo.sil and check the PDF exists
#   make demo            compile examples/demo.sil to examples/demo.pdf
#   make clean           remove generated files

SILE_PATH := $(CURDIR)

.PHONY: build check test test-integration demo clean

build:
	moonc packages/lilypond/init.moon

check:
	moonc packages/lilypond/init.moon
	git diff --exit-code packages/lilypond/init.lua

test:
	busted

test-integration: demo
	test -s examples/demo.pdf

demo: build
	SILE_PATH="$(SILE_PATH)" sile examples/demo.sil

clean:
	rm -rf tmp-ly examples/demo.pdf
