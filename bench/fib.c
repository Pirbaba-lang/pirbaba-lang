long fib(long n){ if(n<2) return n; return fib(n-1)+fib(n-2); }
int main(){ return fib(30)==832040?42:1; }
