/* FFI fixture: C side for tests/cases/ffi_*.prr.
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
/* Wide imports (compiler-unblock): 7/8 argument words, SysV stack
   args past the 6th int word. Weighted so arg order is proven. */
int64_t c_sum7(int64_t a, int64_t b, int64_t c, int64_t d, int64_t e, int64_t f, int64_t g) {
  return a + 2*b + 3*c + 4*d + 5*e + 6*f + 7*g;
}
int64_t c_sum8(int64_t a, int64_t b, int64_t c, int64_t d, int64_t e, int64_t f, int64_t g, int64_t h) {
  return a + 2*b + 3*c + 4*d + 5*e + 6*f + 7*g + 8*h;
}
double c_fsum7(double a, double b, double c, double d, double e, double f, double g) {
  return a + b + c + d + e + f + g;
}
int64_t c_mix7(int64_t a, double b, int64_t c, double d, int64_t e, int64_t f, int64_t g) {
  return a + c + e + f + g + (int64_t)(b + d);
}
/* glReadPixels-shaped: 7 params, last is the stack arg. */
int64_t c_pixels(int32_t x, int32_t y, int32_t w, int32_t h, uint32_t fmt, uint32_t ty, unsigned char *p) {
  p[0] = (unsigned char)(x + y + w + h + (int32_t)fmt + (int32_t)ty);
  return p[0];
}
#ifdef FFI_C_MAIN
int64_t pir_add(int64_t a, int64_t b);
double pir_fadd(double x, double y);
int64_t pir_str_len(struct pirbaba_str s);
int64_t pir_renamed(int64_t a, int64_t b);
int64_t pir_apply(int64_t (*f)(int64_t), int64_t x);
void pir_void(int64_t *p);
static int64_t dbl(int64_t x) { return x * 2; }
int main(void) {
  struct pirbaba_str s = { "pirbaba", 7 };
  if (pir_add(20, 22) != 42) return 1;
  if (pir_fadd(1.5, 2.5) != 4.0) return 2;
  if (pir_str_len(s) != 7) return 3;
  if (pir_renamed(20, 22) != 42) return 4;
  if (pir_apply(dbl, 21) != 42) return 5;
  int64_t v = 0; pir_void(&v); if (v != 7) return 6;
  return 42;
}
#endif

/* LC1/LC2/LC3/LC5/LC9/LC21 fixture additions. */
#include <stdarg.h>
#include <stddef.h>
int64_t c_vsum(int64_t n, ...) {
  va_list ap; va_start(ap, n); int64_t s = 0;
  for (int64_t i = 0; i < n; i++) s += va_arg(ap, int64_t);
  va_end(ap); return s;
}
double c_vmix(int64_t n, ...) {
  va_list ap; va_start(ap, n); double s = 0;
  for (int64_t i = 0; i < n; i++) s += va_arg(ap, double);
  va_end(ap); return s;
}
void c_void_set(int64_t *p) { *p = 41; }
int64_t c_apply(int64_t (*f)(int64_t), int64_t x) { return f(x); }
void *memcpy(void *dst, const void *src, size_t n) {
  unsigned char *d = dst; const unsigned char *s = src;
  for (size_t i = 0; i < n; i++) d[i] = s[i];
  return dst;
}
int64_t c_counter = 40;
int32_t c_flag = 1;
double c_ratio = 1.5;
char c_byte = -3;
/* LC21: return f32 with the f64 pattern left in the upper half
   of xmm0, like glibc sinf/cosf. Bitcast must still be binary32. */
float c_f32_dirty(float x) {
  float f = x + 0.5f;
  double d = (double)f;
  __asm__ volatile("movsd %1, %%xmm0\n\tmovss %0, %%xmm0" :: "x"(f), "x"(d) : "xmm0");
  return f;
}
