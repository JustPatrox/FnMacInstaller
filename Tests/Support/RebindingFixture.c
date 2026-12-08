// Test-only coexistence fixture. It performs no gameplay or platform changes.
#include "fishhook.h"
#include <stdio.h>
#include <fcntl.h>
#include <stdarg.h>
#include <errno.h>
static int (*oldOpen)(const char *,int,...);
static FILE *(*oldFopen)(const char *,const char *);
static unsigned calls;
unsigned RebindingCalls(void){return calls;}
static int wrapperOpen(const char *path,int flags,...){
 mode_t mode=0;if(flags&O_CREAT){va_list ap;va_start(ap,flags);mode=(mode_t)va_arg(ap,int);va_end(ap);}
 calls++;if(!oldOpen){errno=ENOSYS;return -1;}return oldOpen(path,flags,mode);
}
static FILE *wrapperFopen(const char *p,const char *m){calls++;if(!oldFopen){errno=ENOSYS;return NULL;}return oldFopen(p,m);}
__attribute__((constructor)) static void load(void){
 struct rebinding b[]={{"open",wrapperOpen,(void**)&oldOpen},{"fopen",wrapperFopen,(void**)&oldFopen}};
 rebind_symbols(b,2);
}
