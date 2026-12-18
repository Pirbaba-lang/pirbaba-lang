int main(){
  double a=1.0000001, b=0.0000001, three=3.0;
  double s=0.0, x=1.0;
  for(long i=0;i<2000000;i++){
    x = x * a + b;
    s = s + x * x - x / three;
    if(x > 2.0) x = x - 1.0;
  }
  return (s > 1000000.0 && (long)(x * 1000.0) > 0) ? 42 : 1;
}
