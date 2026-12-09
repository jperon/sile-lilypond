# Makefile for sile-lilypond
#
# Usage:
#   make demo     compile examples/demo.sil to examples/demo.pdf
#   make clean    remove generated files

SILE_PATH := $(CURDIR)

.PHONY: demo clean

demo:
	SILE_PATH="$(SILE_PATH)" sile examples/demo.sil

clean:
	rm -rf tmp-ly examples/demo.pdf
