// Synthetic local-only queries. Real missing private socket; no keychain accesses.
#import <Foundation/Foundation.h>
#import <Security/Security.h>
#include <time.h>
#include <sys/wait.h>
static NSString *fixtureHome;
static OSStatus mockAdd(CFDictionaryRef q,CFTypeRef *out){return errSecMissingEntitlement;}
static OSStatus mockCopy(CFDictionaryRef q,CFTypeRef *out){return errSecMissingEntitlement;}
static OSStatus mockUpdate(CFDictionaryRef q,CFDictionaryRef p){return errSecMissingEntitlement;}
static OSStatus mockDelete(CFDictionaryRef q){return errSecMissingEntitlement;}
BOOL FnMacIsCompatibilityProcess(void){return YES;}
void FnMacSessionPublishHome(void){}
static NSString *testHome(void){return fixtureHome;}
#define NSHomeDirectory testHome
#define SecItemAdd mockAdd
#define SecItemCopyMatching mockCopy
#define SecItemUpdate mockUpdate
#define SecItemDelete mockDelete
#ifndef SESSION_SOURCE
#define SESSION_SOURCE "../Sources/SessionCompat.m"
#endif
#include SESSION_SOURCE
static double seconds(void){struct timespec t;clock_gettime(CLOCK_MONOTONIC,&t);return t.tv_sec+t.tv_nsec*1e-9;}
int main(int argc,char **argv){@autoreleasepool{
 fixtureHome=[@"/tmp" stringByAppendingPathComponent:[@"fm-" stringByAppendingString:NSUUID.UUID.UUIDString]];
 [[NSFileManager defaultManager]createDirectoryAtPath:fixtureHome withIntermediateDirectories:NO attributes:nil error:nil];
 setenv("FNMAC_SESSION_CHANNEL","012345abcdef",1);
 char pid[24];snprintf(pid,sizeof(pid),"%d",getpid());setenv("FNMAC_SESSION_HOST_PID",pid,1);
#ifdef CONNECT_GRACE_FIX
 // Simulate a query after the startup grace period, with an absent broker.
 sessionConnectDeadline=seconds()+(argc>1 ? 0.25 : -1);
#endif
 NSDictionary *q=@{(__bridge id)kSecClass:(__bridge id)kSecClassGenericPassword,
  (__bridge id)kSecAttrService:@"synthetic.latency",(__bridge id)kSecAttrAccount:@"synthetic"};
 double begin=seconds();
 OSStatus a=broker(@"read",q,nil,nil,NULL),b=broker(@"read",q,nil,nil,NULL);
 double elapsed=seconds()-begin;
 printf("ABSENT_SERVICE_CALLS=2 STATUS_A=%d STATUS_B=%d WALL_MS=%.1f\n",(int)a,(int)b,elapsed*1000);
#ifdef CONNECT_GRACE_FIX
 // Recover without a negative cache: a newly available, PID-checked listener
 // returns the existing error status; no keychain values are sent or requested.
 NSData *reply=[NSPropertyListSerialization dataWithPropertyList:@{@"schema":@1,@"status":@(errSecItemNotFound)}
    format:NSPropertyListBinaryFormat_v1_0 options:0 error:nil];
 struct sockaddr_un addr={.sun_family=AF_UNIX,.sun_len=sizeof(struct sockaddr_un)};
 strlcpy(addr.sun_path,[[fixtureHome stringByAppendingPathComponent:@".fm-012345abcdef"] fileSystemRepresentation],sizeof(addr.sun_path));
 int ready[2];if(pipe(ready)!=0)return 3;
 pid_t child=fork();
 if(child==0){
    close(ready[0]);
    int listener=socket(AF_UNIX,SOCK_STREAM,0);
    if(bind(listener,(struct sockaddr *)&addr,sizeof(addr))!=0 || listen(listener,1)!=0)_exit(3);
    char marker=1;write(ready[1],&marker,1);close(ready[1]);
    int fd=accept(listener,NULL,NULL);if(fd<0)_exit(4);
    uint32_t n;if(!transfer(fd,&n,4,NO))_exit(5);n=ntohl(n);
    if(n>600*1024)_exit(6);void *p=calloc(1,n);if(!transfer(fd,p,n,NO))_exit(7);free(p);
    n=htonl((uint32_t)reply.length);
    BOOL ok=transfer(fd,&n,4,YES)&&transfer(fd,(void *)reply.bytes,reply.length,YES);
    close(fd);close(listener);_exit(ok?0:8);
 }
 if(child<0)return 9;
 close(ready[1]);char marker=0;ssize_t got=read(ready[0],&marker,1);close(ready[0]);
 if(got!=1||marker!=1)return 11;
 snprintf(pid,sizeof(pid),"%d",child);setenv("FNMAC_SESSION_HOST_PID",pid,1);
 OSStatus restored=broker(@"read",q,nil,nil,NULL);
 int status=0;waitpid(child,&status,0);
 printf("RECOVERED_AFTER_ABSENCE=%s\n",restored==errSecItemNotFound && status==0 ? "PASS":"FAIL");
 if(restored!=errSecItemNotFound || status!=0)return 10;
#endif
 [[NSFileManager defaultManager]removeItemAtPath:fixtureHome error:nil];
 if(a!=errSecNotAvailable||b!=errSecNotAvailable)return 2;
#ifdef CONNECT_GRACE_FIX
 return argc>1 ? (elapsed>=0.20 && elapsed<1.0 ? 0:1) : (elapsed<0.1?0:1);
#else
 return elapsed>=9.9?0:1;
#endif
}}
