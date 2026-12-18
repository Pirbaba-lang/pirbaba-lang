#include <pthread.h>
#include <stdatomic.h>
static _Atomic long counter;
static void *bump(void *arg) {
  (void)arg;
  for (long i = 0; i < 500000; i++) atomic_fetch_add(&counter, 1);
  return 0;
}
int main(void) {
  pthread_t t[4];
  for (int i = 0; i < 4; i++) pthread_create(&t[i], 0, bump, 0);
  for (int i = 0; i < 4; i++) pthread_join(t[i], 0);
  return atomic_load(&counter) == 2000000 ? 42 : 2;
}
