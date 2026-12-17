int main(void){ long a[64]; for(long i=0;i<64;i++)a[i]=i+1; long total=0;
 for(long rep=0;rep<20000;rep++) for(long j=0;j<64;j++) total+=a[j]*a[63-j];
 return total==1740800000L?42:1; }
