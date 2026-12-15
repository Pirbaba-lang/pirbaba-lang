# Build the assembly-written Ferrum compiler.
AS := as
LD := ld

all: ferroc

ferroc: ferroc.s
	$(AS) ferroc.s -o ferroc.o
	$(LD) ferroc.o -o ferroc

test: ferroc
	./tests/run_tests.sh

clean:
	rm -f ferroc ferroc.o

.PHONY: all test clean
