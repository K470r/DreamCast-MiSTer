// compara lo que calcula el core en FSRRA y FSCA con el modelo del chip de skmp
#include <stdio.h>
#include <stdlib.h>
#include <math.h>
#include "sh4_fpu_approx.h"
#pragma STDC FENV_ACCESS ON
static uint32_t tq[1025];
static uint32_t core_sin(uint32_t i){ i&=0xffff; uint32_t x=(i&0x4000)?0x4000-(i&0x3fff):(i&0x3fff); int neg=i>>15; uint32_t kk=x>>4;
 uint32_t t0=kk==1024?0x40000000:tq[kk], t1=kk>=1023?0x40000000:tq[kk+1]; uint32_t v=t0+(uint32_t)(((uint64_t)(t1-t0)*(x&15))>>4);
 if(!v) return (uint32_t)neg<<31; int p=31-__builtin_clz(v); uint32_t nm=v<<(30-p); uint32_t mr=((nm>>7)&0x7fffff)+((nm>>6)&1); uint32_t e=97+p+(mr>>23); return ((uint32_t)neg<<31)|(e<<23)|(mr&0x7fffff);}
static int64_t ord(uint32_t b){return (b>>31)?-(int64_t)(b&0x7fffffff):(int64_t)b;}
static double f(uint32_t b){float x;memcpy(&x,&b,4);return x;}
int main(int c,char**v){ FILE*h=fopen(v[1],"r"); char l[99]; int n=0; while(n<1024&&fgets(l,99,h)) if(l[0]!='/'&&l[0]!='@') tq[n++]=strtoul(l,0,16); tq[1024]=0x40000000; printf("tabla %d\n",n);
 long H[12]={0}; long N=0; double eh=0,ec=0; int64_t mx=0;
 for(int par=0;par<2;par++) for(uint32_t m=0;m<0x800000;m++){ uint32_t x=((127+par)<<23)|m; float fx; memcpy(&fx,&x,4); float r=1.0f/sqrtf(fx); uint32_t a,b=sh4_fsrra(x,0); memcpy(&a,&r,4); int64_t d=ord(a)-ord(b); if(llabs(d)>mx)mx=llabs(d); H[d<-5?0:d>5?10:d+5]++; N++; double t=1/sqrt((double)fx); eh=fmax(eh,fabs(f(b)-t)/t); ec=fmax(ec,fabs(f(a)-t)/t);} 
 printf("FSRRA %ld casos, max dif %ld ulp, err rel max chip %.3g core %.3g\n",N,(long)mx,eh,ec); for(int i=0;i<11;i++) printf(" %+d: %.3f%%\n",i-5,100.0*H[i]/N);
 long eq=0,l1=0; double am=0,ah=0,ac=0; int zs=0; long big=0; for(uint32_t i=0;i<65536;i++){ uint32_t a=core_sin(i),b=sh4_fsca_sin(i,0); double t=sin(i*2*M_PI/65536); if(a==b)eq++; int64_t d=llabs(ord(a)-ord(b)); if(d<=1)l1++; if(d>8)big++; am=fmax(am,fabs(f(a)-f(b))); ah=fmax(ah,fabs(f(b)-t)); ac=fmax(ac,fabs(f(a)-t)); if((i&0x3fff)==0) printf(" sin(%04x) core %08x chip %08x\n",i,a,b);} 
 printf("FSCA 65536: iguales %ld (%.1f%%), <=1ulp %ld, >8ulp %ld; dif abs max core-chip 2^%.2f; err abs max chip 2^%.2f core 2^%.2f\n",eq,eq/655.36,l1,big,log2(am),log2(ah),log2(ac)); uint32_t sp[]={0,0x80000000,0x7f800000,0xff800000,0x7fc00000,0xbf800000,0x3f800000,0x40800000,0x00800000,0x7f7fffff,1}; for(int i=0;i<11;i++) printf(" fsrra(%08x) chip %08x\n",sp[i],sh4_fsrra(sp[i],0)); }
