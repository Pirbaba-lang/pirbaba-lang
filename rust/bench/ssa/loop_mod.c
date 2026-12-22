/* SSA bench: loop_mod -- s += i % 7 for i in [0, 300000000).
   Expected output: 899999997 */
#include <stdio.h>
#include <stdint.h>
int main(void) {
  int64_t s = 0;
  for (int64_t i = 0; i < 300000000; i++) s += i % 7;
  printf("%lld\n", (long long)s);
  return 0;
}
