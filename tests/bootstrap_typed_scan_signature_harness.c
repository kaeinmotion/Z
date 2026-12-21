#include "z_rt.h"
#include <string.h>
#include <stdio.h>
#include <stdlib.h>
#include <stdint.h>
#include <stdbool.h>
int64_t z_lex_bytes(const int64_t *,int64_t,int64_t,int64_t *,int64_t);
int64_t z_token_length(const int64_t *,int64_t,int64_t,int64_t);
int64_t z_token_end(const int64_t *,int64_t,int64_t,int64_t);
int64_t z_signature_type_end(const int64_t *,int64_t,const int64_t *,int64_t,int64_t,int64_t);
bool z_parse_signature(const int64_t *,int64_t,const int64_t *,int64_t,int64_t,int64_t,int64_t *,int64_t);
bool z_parse_signature_ref(const int64_t *,int64_t,const int64_t *,int64_t,int64_t,int64_t,int64_t *,int64_t);
static uint32_t rng=1729;
static uint32_t rand32(void) {rng^=rng<<13;rng^=rng>>17;rng^=rng<<5;return rng;}
int main(void) {
 FILE *f=fopen("bootstrap/signature.z","rb"); if(!f)return 2;
 char raw[16384];size_t n=fread(raw,1,sizeof(raw)-1,f);fclose(f);raw[n]=0;
 char *begin=strstr(raw,"def parse_signature(");if(!begin)return 3;
 int len=(int)(raw+n-begin); int64_t src[16384],tok[16384],a[517],b[517];
 for(int test=0;test<20000;test++) {
  for(int i=0;i<len;i++)src[i]=(unsigned char)begin[i];
  int edits=test%5==0?0:1+rand32()%4;
  for(int j=0;j<edits;j++){int p=rand32()%len;src[p]=(unsigned char)(32+rand32()%96);}
  int count=test%7==0?(int)(rand32()%(len+1)):len;
  int start=test%11==0?(int)(rand32()%(count+1)):0;
  int cap=test%3==0?rand32()%50:517;
  memset(tok,0,sizeof(tok));for(int i=0;i<517;i++)a[i]=b[i]=-999;
  z_lex_bytes(src,16384,count,tok,16384);
  bool x=z_parse_signature_ref(src,16384,tok,16384,count,start,a,cap);
  bool y=z_parse_signature(src,16384,tok,16384,count,start,b,cap);
  if(x!=y||memcmp(a,b,sizeof(a))!=0){printf("mismatch test=%d count=%d start=%d cap=%d ref=%d got=%d\n",test,count,start,cap,x,y);for(int i=0;i<cap;i++)if(a[i]!=b[i])printf("slot %d %lld %lld\n",i,(long long)a[i],(long long)b[i]);return 1;}
 }
 puts("20000 differential cases passed");return 0;
}
