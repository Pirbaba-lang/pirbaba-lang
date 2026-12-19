/* C main using the generated header (pirbaba header ffi47_en.prr ffi47.h). */
#include "ffi47.h"
int main(void) {
  struct pirbaba_str s = { "pirbaba", 7 };
  if (pir_add(20, 22) != 42) return 1;
  if (pir_fadd(1.5, 2.5) != 4.0) return 2;
  if (pir_str_len(s) != 7) return 3;
  if (c_add(1, 2) != 3) return 4;
  return 42;
}
