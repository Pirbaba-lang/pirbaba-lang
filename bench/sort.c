int main(void){ long a[64],check=0;
 for(long rep=0;rep<300;rep++){ for(long i=0;i<64;i++)a[i]=64-i;
  for(long n=64;n>1;n--) for(long j=0;j+1<n;j++) if(a[j]>a[j+1]){long t=a[j];a[j]=a[j+1];a[j+1]=t;}
  check+=a[0]+a[63]; }
 return check==19500?42:1; }
