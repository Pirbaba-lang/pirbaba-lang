/* SSA bench: gcd_loop -- Euclid gcd of 5000000 deterministic pairs,
   summed. Pair generation stays well inside i64 (i * 2654435761 < 2^54).
   Expected output: 42585715 */
#include <stdio.h>
#include <stdint.h>
static int64_t gcd(int64_t a, int64_t b) {
  while (b != 0) {
    int64_t t = a % b;
    a = b;
    b = t;
  }
  return a;
}
int main(void) {
  int64_t s = 0;
  for (int64_t i = 1; i <= 5000000; i++) {
    int64_t a = (i * 2654435761LL) % 1000003 + 1;
    int64_t b = (i * 40503LL) % 999983 + 1;
    s += gcd(a, b);
  }
  printf("%lld\n", (long long)s);
  return 0;
}
