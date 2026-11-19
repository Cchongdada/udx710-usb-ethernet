#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <fcntl.h>
#include <unistd.h>
static int pick(unsigned char *b,size_t n){size_t i=0;int cfg=-1;while(i+2<=n){unsigned l=b[i],t=b[i+1];if(l<2||i+l>n)return -1;if(t==2&&l>=9){cfg=b[i+5];printf("CONFIG %d\n",cfg);}if(t==4&&l>=9){printf("INTERFACE cfg=%d class=%u\n",cfg,b[i+5]);if(cfg>0&&b[i+5]==255)return cfg;}i+=l;}return -1;}
int main(int c,char **v){unsigned char b[65536];char p[512],val[24];size_t sz=0;ssize_t n,w;int f,x,inspect=c==3&&!strcmp(v[1],"--inspect");if(c!=2&&!inspect)return 2;snprintf(p,sizeof(p),inspect?"%s":"%s/descriptors",inspect?v[2]:v[1]);f=open(p,O_RDONLY);if(f<0){perror("descriptors");return 3;}while(sz<sizeof(b)&&(n=read(f,b+sz,sizeof(b)-sz))>0)sz+=n;close(f);x=pick(b,sz);printf("VENDOR_CONFIGURATION=%d bytes=%zu\n",x,sz);fflush(stdout);if(x<1)return 4;if(inspect)return 0;snprintf(p,sizeof(p),"%s/bConfigurationValue",v[1]);f=open(p,O_WRONLY);if(f<0){perror("config");return 5;}n=snprintf(val,sizeof(val),"%d\n",x);w=write(f,val,n);close(f);if(w!=n){perror("set config");return 6;}puts("CONFIGURATION_WRITE_OK");return 0;}
