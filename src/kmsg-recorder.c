#define _GNU_SOURCE
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>
#include <string.h>
#include <stdio.h>
#include <time.h>
int main(int argc,char **argv) {
 int in,out,crash=0; char b[16384]; ssize_t n; size_t total=0;
 struct timespec pause={0,20000000};
 if(argc!=2) return 2;
 in=open("/dev/kmsg",O_RDONLY|O_NONBLOCK); if(in<0){perror("kmsg");return 3;}
 out=open(argv[1],O_WRONLY|O_CREAT|O_TRUNC|O_DSYNC,0600); if(out<0){perror("log");return 4;}
 lseek(in,0,SEEK_END);
 write(out,"RECORDER_READY\n",15);
 while(total<2*1024*1024) {
  n=read(in,b,sizeof(b)-1);
  if(n<0){if(errno==EPIPE)continue;if(errno==EAGAIN||errno==EINTR){nanosleep(&pause,0);continue;}break;}
  if(n==0){nanosleep(&pause,0);continue;} b[n]=0;
  if(strstr(b,"BUG:")||strstr(b,"Oops:")||strstr(b,"Unable to handle"))crash=1;
  if(crash||strstr(b,"CODEX_")||strstr(b,"usb")||strstr(b,"dwc")||strstr(b,"r815")||strstr(b,"xhci")||strstr(b,"panic")||strstr(b,"Call trace")) {
   ssize_t off=0;
   while(off<n){ssize_t k=write(out,b+off,n-off);if(k<0){if(errno==EINTR)continue;close(out);close(in);return 5;}off+=k;}
   total+=(size_t)n;
  }
 }
 close(out);close(in);return 0;
}
