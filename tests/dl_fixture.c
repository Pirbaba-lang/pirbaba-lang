/* Fixture shared library for std/dl.prr tests (tests/run.sh
 * builds it with cc -shared -fPIC and passes its path as argv[1]
 * to tests/cases/dl_{en,bn,banglish}.prr). */
#include <stdint.h>

int64_t pir_dl_answer(void) { return 42; }
int64_t pir_dl_add(int64_t a, int64_t b) { return a + b; }
int64_t pir_dl_sum3(int64_t a, int64_t b, int64_t c) { return a + b + c; }
int64_t pir_dl_first_byte(const unsigned char *p) { return p[0]; }
