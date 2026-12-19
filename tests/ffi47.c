/* step47 FFI fixture: C side for tests/cases/ffi47_*.prr.
   pirbaba_str is the C view of Pirbaba &str (ptr+len, SysV two regs). */
#include <stdint.h>
#include <stdbool.h>
struct pirbaba_str { const char *ptr; int64_t len; };
int64_t c_add(int64_t a, int64_t b) { return a + b; }
int64_t c_strlen(const unsigned char *s) { int64_t n = 0; while (s[n]) n++; return n; }
int64_t c_str_len(struct pirbaba_str s) { return s.len; }
double c_fadd(double x, double y) { return x + y; }
double c_mix(int64_t a, double x, int64_t b) { return (double)a + x + (double)b; }
int64_t c_ptr_sum(const int64_t *p) { return p[0] + 1; }
bool c_bool_not(bool b) { return !b; }
int32_t c_i32_add(int32_t a, int32_t b) { return a + b; }
#ifdef FFI47_C_MAIN
int64_t pir_add(int64_t a, int64_t b);
double pir_fadd(double x, double y);
int64_t pir_str_len(struct pirbaba_str s);
int main(void) {
  struct pirbaba_str s = { "pirbaba", 7 };
  if (pir_add(20, 22) != 42) return 1;
  if (pir_fadd(1.5, 2.5) != 4.0) return 2;
  if (pir_str_len(s) != 7) return 3;
  return 42;
}
#endif
