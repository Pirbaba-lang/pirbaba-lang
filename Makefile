# Pirbaba build entry points. The seed compiler is hand-written
# x86-64 assembly (compiler/seed/); it builds the self-hosted
# compiler (compiler/main.prr + compiler/*.prr modules), which
# then compiles itself (stage2 == stage3, checked by tests).
.PHONY: seed compiler test conformance bench release clean

seed:
	sh scripts/build-seed.sh pirbabac

compiler: seed
	./pirbabac compiler/main.prr stage1.s
	as stage1.s -o stage1.o
	ld stage1.o -o pirbaba
	rm -f stage1.s stage1.o

test:
	sh tests/run.sh

conformance:
	sh tests/conformance.sh

bench:
	sh bench/bench.sh

release:
	sh scripts/release.sh

clean:
	rm -f pirbabac pirbaba stage1.s stage1.o
