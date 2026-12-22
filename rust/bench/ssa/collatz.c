/* SSA bench: collatz -- total Collatz steps for n in [1, 1000000].
   Expected output: 131434424 */
#include <stdio.h>
#include <stdint.h>
int main(void) {
  int64_t total = 0;
  for (int64_t n = 1; n <= 1000000; n++) {
    int64_t x = n;
    while (x > 1) {
      if (x % 2 == 0) x = x / 2;
      else x = 3 * x + 1;
      total++;
    }
  }
  printf("%lld\n", (long long)total);
  return 0;
}
