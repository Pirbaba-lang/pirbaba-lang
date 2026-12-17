int main(void){ long total=0;
 for(long rep=0;rep<5;rep++){ long count=0;
  for(long n=2;n<10000;n++){ long prime=1;
   for(long d=2;d*d<=n;d++) if(n%d==0) prime=0;
   count+=prime; }
  total+=count; }
 return total==6145?42:1; }
