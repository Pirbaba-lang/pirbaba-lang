# Build the assembly-written Pirba compiler.
AS := as
LD := ld

all: pirbac

pirbac: pirbac.s
	$(AS) pirbac.s -o pirbac.o
	$(LD) pirbac.o -o pirbac

test: pirbac
	./tests/run_tests.sh

clean:
	rm -f pirbac pirbac.o

.PHONY: all test clean
