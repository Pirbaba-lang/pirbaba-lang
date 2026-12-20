/* Fixture shared library for std/dl.prr tests (tests/run.sh
 * builds it with cc -shared -fPIC and passes its path as argv[1]
 * to tests/cases/dl_{en,bn,banglish}.prr). */
#include <stdint.h>

int64_t pir_dl_answer(void) { return 42; }
int64_t pir_dl_add(int64_t a, int64_t b) { return a + b; }
int64_t pir_dl_sum3(int64_t a, int64_t b, int64_t c) { return a + b + c; }
int64_t pir_dl_first_byte(const unsigned char *p) { return p[0]; }
int64_t pir_dl_sum4(int64_t a, int64_t b, int64_t c, int64_t d) {
  return a + 2*b + 3*c + 4*d;
}
int64_t pir_dl_sum5(int64_t a, int64_t b, int64_t c, int64_t d, int64_t e) {
  return a + 2*b + 3*c + 4*d + 5*e;
}
int64_t pir_dl_sum6(int64_t a, int64_t b, int64_t c, int64_t d, int64_t e, int64_t f) {
  return a + 2*b + 3*c + 4*d + 5*e + 6*f;
}
int64_t pir_dl_sum7(int64_t a, int64_t b, int64_t c, int64_t d, int64_t e, int64_t f, int64_t g) {
  return a + 2*b + 3*c + 4*d + 5*e + 6*f + 7*g;
}
int64_t pir_dl_sum8(int64_t a, int64_t b, int64_t c, int64_t d, int64_t e, int64_t f, int64_t g, int64_t h) {
  return a + 2*b + 3*c + 4*d + 5*e + 6*f + 7*g + 8*h;
}
