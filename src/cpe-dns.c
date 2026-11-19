#define _GNU_SOURCE
#include <arpa/inet.h>
#include <errno.h>
#include <net/if.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <unistd.h>
static unsigned u16(const unsigned char *p){return ((unsigned)p[0]<<8)|p[1];}
static int skip(const unsigned char *b,size_t n,size_t *p){
 while(*p<n){unsigned v=b[(*p)++];if(!v)return 0;if((v&192)==192){if(*p>=n)return -1;(*p)++;return 0;}if(v>63||*p+v>n)return -1;*p+=v;}return -1;
}
int main(int argc,char **argv){
 unsigned char q[512]={0},b[4096];size_t pos=12,i;int fd,af,typ=28,found=0;unsigned id=(getpid()^0x6c51)&65535;
 struct sockaddr_storage ss={0};socklen_t sl;struct timeval tv={3,0};ssize_t n;
 if(argc<4||argc>5||strlen(argv[1])>=IFNAMSIZ||strlen(argv[3])>253)return 2;
 if(argc==5&&!strcmp(argv[4],"A"))typ=1;
 af=strchr(argv[2],':')?AF_INET6:AF_INET;
 if(af==AF_INET){struct sockaddr_in *a=(void*)&ss;a->sin_family=af;a->sin_port=htons(53);if(inet_pton(af,argv[2],&a->sin_addr)!=1)return 2;sl=sizeof(*a);}
 else {struct sockaddr_in6 *a=(void*)&ss;a->sin6_family=af;a->sin6_port=htons(53);if(inet_pton(af,argv[2],&a->sin6_addr)!=1)return 2;sl=sizeof(*a);}
 q[0]=id>>8;q[1]=id;q[2]=1;q[5]=1;
 const char *p=argv[3];while(*p){const char *e=strchr(p,'.');size_t z=e?(size_t)(e-p):strlen(p);if(!z||z>63||pos+z+6>sizeof(q))return 2;q[pos++]=z;memcpy(q+pos,p,z);pos+=z;if(!e)break;p=e+1;}
 q[pos++]=0;q[pos++]=0;q[pos++]=typ;q[pos++]=0;q[pos++]=1;
 fd=socket(af,SOCK_DGRAM,0);if(fd<0)return 3;
 if(setsockopt(fd,SOL_SOCKET,SO_BINDTODEVICE,argv[1],strlen(argv[1])+1)||setsockopt(fd,SOL_SOCKET,SO_RCVTIMEO,&tv,sizeof(tv))||connect(fd,(void*)&ss,sl)){perror("DNS socket");close(fd);return 3;}
 if(send(fd,q,pos,0)!=(ssize_t)pos){close(fd);return 3;}
 n=recv(fd,b,sizeof(b),0);close(fd);if(n<12||u16(b)!=id||(b[3]&15)||!(b[2]&128))return 4;
 pos=12;for(i=0;i<u16(b+4);i++){if(skip(b,n,&pos)||pos+4>(size_t)n)return 4;pos+=4;}
 for(i=0;i<u16(b+6);i++){
  if(skip(b,n,&pos)||pos+10>(size_t)n)return 4;
  unsigned t=u16(b+pos),len=u16(b+pos+8);pos+=10;if(pos+len>(size_t)n)return 4;
  if(t==(unsigned)typ&&len==(typ==1?4:16)){char text[INET6_ADDRSTRLEN];if(inet_ntop(typ==1?AF_INET:AF_INET6,b+pos,text,sizeof(text))){puts(text);found=1;}}
  pos+=len;
 }
 return found?0:5;
}
