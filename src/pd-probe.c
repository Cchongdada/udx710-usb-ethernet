#define _GNU_SOURCE
#include <arpa/inet.h>
#include <errno.h>
#include <ifaddrs.h>
#include <fcntl.h>
#include <net/if.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/socket.h>
#include <sys/time.h>
#include <time.h>
#include <unistd.h>
static unsigned u16(const unsigned char *b){return (unsigned)b[0]*256+b[1];}
static void put16(unsigned char *b,unsigned v){b[0]=v>>8;b[1]=v;}
static int result(const char *s){printf("{\"state\":\"%s\"}\n",s);return 0;}
int main(int argc,char **argv){
 unsigned char q[128]={1},wire[136]={0},b[2048],rnd[19];int fd,rfd,idx,i;size_t p=4;struct ifaddrs *list,*it;struct sockaddr_in6 local={0},dest={0};struct timeval tv={1,0};time_t start;int sends=0;const long when[3]={0,3,7};
 if(argc!=2||strncmp(argv[1],"sipa_eth",8)||strlen(argv[1])!=9)return result("invalid-interface");
 idx=if_nametoindex(argv[1]);if(!idx)return result("no-interface");
 if(getifaddrs(&list))return result("interface-error");
 for(it=list;it;it=it->ifa_next)if(it->ifa_addr&&it->ifa_addr->sa_family==AF_INET6&&!strcmp(it->ifa_name,argv[1])){struct sockaddr_in6 *a=(void*)it->ifa_addr;if(IN6_IS_ADDR_LINKLOCAL(&a->sin6_addr)){local=*a;break;}}
 freeifaddrs(list);if(!local.sin6_family)return result("no-link-local");
 rfd=open("/dev/urandom",0);if(rfd<0||read(rfd,rnd,sizeof(rnd))!=(ssize_t)sizeof(rnd)){if(rfd>=0)close(rfd);return result("random-error");}close(rfd);
 memcpy(q+1,rnd,3);put16(q+p,1);put16(q+p+2,18);put16(q+p+4,4);memcpy(q+p+6,rnd+3,16);p+=22;
 put16(q+p,25);put16(q+p+2,12);memcpy(q+p+4,"CDPD",4);p+=16;
 put16(q+p,8);put16(q+p+2,2);p+=6;
 fd=socket(AF_INET6,SOCK_RAW,IPPROTO_UDP);if(fd<0)return result("socket-error");
 local.sin6_port=0;local.sin6_scope_id=idx;
 if(setsockopt(fd,SOL_SOCKET,SO_BINDTODEVICE,argv[1],strlen(argv[1])+1)||bind(fd,(void*)&local,sizeof(local))){int e=errno;close(fd);return result(e==EADDRINUSE?"dhcpv6-port-busy":"bind-error");}
 setsockopt(fd,SOL_SOCKET,SO_RCVTIMEO,&tv,sizeof(tv));setsockopt(fd,IPPROTO_IPV6,IPV6_MULTICAST_IF,&idx,sizeof(idx));i=1;setsockopt(fd,IPPROTO_IPV6,IPV6_MULTICAST_HOPS,&i,sizeof(i));
 dest.sin6_family=AF_INET6;dest.sin6_port=0;dest.sin6_scope_id=idx;inet_pton(AF_INET6,"ff02::1:2",&dest.sin6_addr);
 i=6;if(setsockopt(fd,IPPROTO_IPV6,IPV6_CHECKSUM,&i,sizeof(i))){close(fd);return result("checksum-unavailable");}
 put16(wire,546);put16(wire+2,547);put16(wire+4,p+8);
 start=time(NULL);
 while(time(NULL)-start<10){
  long elapsed=time(NULL)-start;
  if(sends<3&&elapsed>=when[sends]){sends++;put16(q+p-2,elapsed*100);memcpy(wire+8,q,p);if(sendto(fd,wire,p+8,0,(void*)&dest,sizeof(dest))<0){close(fd);return result("send-error");}}
  ssize_t n=recv(fd,b,sizeof(b),0);if(n<12||u16(b)!=547||u16(b+2)!=546)continue;memmove(b,b+8,n-8);n-=8;if((b[0]!=2&&b[0]!=7)||memcmp(b+1,q+1,3))continue;
  size_t x=4;int client_ok=0,found_pd=0;char prefix[INET6_ADDRSTRLEN]={0};unsigned plen=0;
  while(x+4<=(size_t)n){unsigned code=u16(b+x),len=u16(b+x+2);x+=4;if(x+len>(size_t)n)break;
   if(code==1&&len==18&&!memcmp(b+x,q+8,18))client_ok=1;
   if(code==13&&len>=2&&u16(b+x)==6)found_pd=-1;
   if(code==25&&len>=12){size_t y=x+12,end=x+len;while(y+4<=end){unsigned c=u16(b+y),l=u16(b+y+2);y+=4;if(y+l>end)break;if(c==26&&l>=25){plen=b[y+8];inet_ntop(AF_INET6,b+y+9,prefix,sizeof(prefix));found_pd=1;}if(c==13&&l>=2&&u16(b+y)==6)found_pd=-1;y+=l;}}
   x+=len;
  }
  if(client_ok&&!found_pd){close(fd);return result("response-without-prefix");}
  if(client_ok&&found_pd){close(fd);if(found_pd<0)return result("no-prefix-available");printf("{\"state\":\"offered\",\"prefix\":\"%s/%u\",\"leased\":false}\n",prefix,plen);return 0;}
 }
 close(fd);return result("no-response");
}
