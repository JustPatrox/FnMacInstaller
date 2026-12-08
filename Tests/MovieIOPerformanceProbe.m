#import <Foundation/Foundation.h>
#include <stdio.h>
#include <stdarg.h>
#include <stdatomic.h>
#include <sys/stat.h>
#include <mach/mach_time.h>
static atomic_uint formatCalls;
static int countedFormat(char *out,size_t size,const char *format,...) {
 atomic_fetch_add(&formatCalls,1);va_list args;va_start(args,format);int n=vsnprintf(out,size,format,args);va_end(args);return n;
}
#undef snprintf
#define snprintf countedFormat
#import "../Sources/MovieCompat.m"
#undef snprintf
BOOL FnMacIsCompatibilityProcess(void){return YES;}
static int failures;
static void check(BOOL ok,const char *name){printf("%s=%s\n",name,ok?"PASS":"FAIL");failures+=!ok;}
int main(void){@autoreleasepool{
 NSString *root=[NSTemporaryDirectory() stringByAppendingPathComponent:[@"FnMacMovieIO-" stringByAppendingString:NSUUID.UUID.UUIDString]];
 [NSFileManager.defaultManager createDirectoryAtPath:root withIntermediateDirectories:YES attributes:nil error:nil];
 char path[4096];snprintf(path,sizeof(path),"%s/FortniteGame/Content/Paks/nonexistent-test.ucas",root.fileSystemRepresentation);
 unsigned bad=0;uint64_t start=mach_absolute_time();
 for(int i=0;i<10000;i++) {int fd=movieOpen(path,O_RDONLY);if(fd>=0 || errno!=ENOENT)bad++;if(fd>=0)close(fd);}
 mach_timebase_info_data_t tb;mach_timebase_info(&tb);double ms=(mach_absolute_time()-start)*(double)tb.numer/tb.denom/1e6;
 printf("NON_MOVIE_MAPPING_FORMATS=%u\n",atomic_load(&formatCalls));
 printf("NON_MOVIE_10000_OPENS_MS=%.3f\n",ms);
 check(bad==0,"UNRELATED_OPEN_RESULTS_PRESERVED");
 check(atomic_load(&formatCalls)==0,"UNRELATED_FILE_FAST_PATH");
 FILE *f=movieFopen(path,"rb");check(!f && errno==ENOENT,"UNRELATED_FOPEN_RESULTS_PRESERVED");if(f)fclose(f);
 char created[4096];snprintf(created,sizeof(created),"%s/created.txt",root.fileSystemRepresentation);
 int fd=movieOpen(created,O_WRONLY|O_CREAT|O_EXCL,0600);struct stat st;
 check(fd>=0 && fstat(fd,&st)==0 && (st.st_mode&0777)==0600,"CREATE_MODE_PRESERVED");if(fd>=0)close(fd);
#ifdef MOVIE_IO_FIX
 check(movieIndex("../../../FortniteGame/Content/Movies/BrightCalm/LoadingIntroWipe.bk2")==0,"RELATIVE_MATCH_PRESERVED");
 check(movieIndex("/tmp/FortniteGame/Content/Movies/BrightCalm/LoadingIntroWipe.bk2")==0,"ABSOLUTE_MATCH_PRESERVED");
 check(movieIndex("/tmp/Other/LoadingIntroWipe.bk2")==-1,"SAME_NAME_OTHER_PATH_REJECTED");
 check(movieIndex("/tmp/../FortniteGame/Content/Movies/BrightCalm/LoadingIntroWipe.bk2")==-1,"TRAVERSAL_REJECTED");
#endif
 [NSFileManager.defaultManager removeItemAtPath:root error:nil];
 printf("MOVIE_IO_FAST_PATH=%s\n",failures?"FAIL":"PASS");return failures?1:0;
}}
