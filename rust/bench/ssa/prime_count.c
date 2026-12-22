/* SSA bench: prime_count -- primes <= 2000000 by odd-only trial division.
   Expected output: 148933 */
#include <stdio.h>
#include <stdint.h>
#include <stdbool.h>
static bool is_prime(int64_t n) {
  for (int64_t d = 3; d * d <= n; d += 2) {
    if (n % d == 0) return false;
  }
  return true;
}
int main(void) {
  int64_t count = 1;
  for (int64_t n = 3; n <= 2000000; n += 2) {
    if (is_prime(n)) count++;
  }
  printf("%lld\n", (long long)count);
  return 0;
}
