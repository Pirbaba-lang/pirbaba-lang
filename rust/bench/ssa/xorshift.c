/* SSA bench: xorshift -- 200000000 xorshift62 steps (state kept in
   [0, 2^62) by masking, so >> is logical on both sides), summed with
   wrapping add. Step takes the state cell by pointer.
   Expected output: -3581226236596379897 */
#include <stdio.h>
#include <stdint.h>
static int64_t xorshift_step(int64_t *state) {
  int64_t x = *state;
  x = (int64_t)(((uint64_t)x ^ ((uint64_t)x << 13)) & 4611686018427387903ULL);
  x = x ^ (x >> 7);
  x = (int64_t)(((uint64_t)x ^ ((uint64_t)x << 17)) & 4611686018427387903ULL);
  *state = x;
  return x;
}
int main(void) {
  int64_t x = 88172645463325252LL & 4611686018427387903LL;
  int64_t s = 0;
  for (int64_t i = 0; i < 200000000; i++) {
    int64_t v = xorshift_step(&x);
    s = (int64_t)((uint64_t)s + (uint64_t)v);
  }
  printf("%lld\n", (long long)s);
  return 0;
}
