#include <pthread.h>
static long base_g;
static long clo(long x){ return x + base_g; }
static void* work(void* p){ long x=(long)p; return (void*)(x+1); }
int main(){
  base_g=3; long (*f)(long)=clo;
  long sum=0; for(long i=0;i<200000;i++) sum+=f(i%7);
  long tsum=0;
  for(long j=0;j<50;j++){ pthread_t t; pthread_create(&t,0,work,(void*)j); void*r; pthread_join(t,&r); tsum+=(long)r; }
  return (sum==1199994 && tsum==1275)?42:1;
}
