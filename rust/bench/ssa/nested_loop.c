/* SSA bench: nested_loop -- 10000 x 30000 double loop, inner body
   depends on the accumulator (no closed form) plus a parity branch.
   Expected output: 1200000035 */
#include <stdio.h>
#include <stdint.h>
int main(void) {
  int64_t s = 0;
  for (int64_t i = 0; i < 10000; i++) {
    for (int64_t j = 0; j < 30000; j++) {
      s += ((s >> 4) ^ j) & 7;
      if (((i + j) & 1) == 0) s += 1;
    }
  }
  printf("%lld\n", (long long)s);
  return 0;
}
