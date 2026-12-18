#include <stdlib.h>
#include <string.h>
static long hash(long k,long cap){ long h=(k%1000003)*1103515245L+(k/1000003)%1000003*40503; if(h<0)h=-h; return h%cap; }
int main(void){
  long *v=0; long n=0,cap=0;
  for(long i=0;i<200000;i++){ if(n==cap){cap=cap?cap*2:8; v=realloc(v,cap*8);} v[n++]=i%97; }
  long sum=0; for(long i=0;i<200000;i++) sum+=v[i];
  long mcap=4096; long *k=calloc(mcap*2,8),*val=calloc(mcap,8); long mn=0;
  for(long i=0;i<2000;i++){ long j=hash(i,mcap); while(k[j*2+1]==1){ if(k[j*2]==i)break; j=(j+1)%mcap; } if(k[j*2+1]!=1){k[j*2]=i;k[j*2+1]=1;mn++;} val[j]=i*2; }
  for(long i=0;i<2000;i++){ long j=hash(i,mcap); while(k[j*2+1]==1){ if(k[j*2]==i){sum+=val[j];break;} j=(j+1)%mcap; } }
  char *s=0; long sn=0,scap=0;
  for(long i=0;i<20000;i++){ if(sn+7>scap){scap=scap?scap*2:16; while(scap<sn+7)scap*=2; s=realloc(s,scap);} memcpy(s+sn,"pirbaba",7); sn+=7; }
  if(sn!=140000) return 3;
  return sum==13597419?42:4;
}
