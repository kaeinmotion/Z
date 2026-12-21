#include "z_rt.h"
#include <string.h>
#include <stdio.h>
int64_t z_lex_bytes(const int64_t *,int64_t,int64_t,int64_t *,int64_t);
bool z_parse_function_header(const int64_t *,int64_t,const int64_t *,int64_t,int64_t,int64_t *,int64_t);
bool z_parse_function_header_ref(const int64_t *,int64_t,const int64_t *,int64_t,int64_t,int64_t *,int64_t);
static unsigned state=923819;
static unsigned rnd(void){state^=state<<13;state^=state>>17;state^=state<<5;return state;}
int main(void){
 char raw[16384];FILE *f=fopen("bootstrap/parser.z","rb");if(!f)return 2;int n=(int)fread(raw,1,sizeof(raw),f);fclose(f);
 int64_t source[16384],tokens[16384],a[517],b[517];
 for(int t=0;t<50000;t++){
  for(int i=0;i<n;i++)source[i]=(unsigned char)raw[i];
  int edits=t%4==0?0:1+rnd()%8;
  for(int j=0;j<edits;j++)source[rnd()%n]=32+rnd()%96;
  int count=t%3==0?rnd()%(n+1):n;int cap=9+rnd()%509;
  z_lex_bytes(source,16384,count,tokens,16384);
  for(int i=0;i<517;i++)a[i]=b[i]=-999;
  bool x=z_parse_function_header_ref(source,16384,tokens,16384,count,a,cap);
  bool y=z_parse_function_header(source,16384,tokens,16384,count,b,cap);
  if(x!=y||memcmp(a,b,sizeof(a))){printf("mismatch %d %d %d\n",t,x,y);return 1;}
 }
 puts("50000 differential cases passed");return 0;
}
