#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <fcntl.h>
#include <errno.h>
#include <unistd.h>
#include <dlfcn.h>
static int failures;
static void check(const char *name,int ok){printf("%s=%s\n",name,ok?"PASS":"FAIL");failures+=!ok;}
static int good(int fd){char b[4]={0};int ok=fd>=0 && read(fd,b,4)==4 && !memcmp(b,"KB2n",4);if(fd>=0)close(fd);return ok;}
int main(int argc,char **argv){
 int fixed=argc>1 && !strcmp(argv[1],"fixed");
 const char *p="../../../FortniteGame/Content/Movies/BrightCalm/LoadingIntroWipe.bk2";
 check("OPEN_MOVIE_READ",good(open(p,O_RDONLY)));
 FILE *f=fopen("../../../FortniteGame/Saved/Bink/Movies/BrightCalm/CRLoadingScreen_Proto.bk2","rb");
 char b[4]={0};int ok=f && fread(b,1,4,f)==4 && !memcmp(b,"KB2n",4);if(f)fclose(f);
 check("FOPEN_MOVIE_READ",ok);
 check("PERSISTENT_MOVIE_READ",good(open("../../../FortniteGame/PersistentDownloadDir/InstalledBundles/FortniteCatchAll/FortniteGame/Content/Movies/BrightCalm/LoadingOutroWipe.bk2",O_RDONLY)));
 int fd=open(p,O_RDWR);check("WRITE_MODE_UNCHANGED",fd<0 && errno==ENOENT);if(fd>=0)close(fd);
 f=fopen(p,"r+");check("FOPEN_UPDATE_UNCHANGED",f==NULL && errno==ENOENT);if(f)fclose(f);
 fd=open("../../../FortniteGame/Content/Movies/BrightCalm/Unknown.bk2",O_RDONLY);check("OTHER_MOVIES_UNCHANGED",fd<0 && errno==ENOENT);if(fd>=0)close(fd);
 fd=open("../../../FortniteGame/Content/Movies/BrightCalm/../LoadingIntroWipe.bk2",O_RDONLY);check("EXTRA_TRAVERSAL_UNCHANGED",fd<0 && errno==ENOENT);if(fd>=0)close(fd);
 fd=open("./missing.txt",O_RDONLY);check("OTHER_PATH_ERRNO",fd<0 && errno==ENOENT);if(fd>=0)close(fd);
 check("EXISTING_FILE_UNCHANGED",good(open("local.bk2",O_RDONLY)));
 char cwd[4096],absolute[4608];getcwd(cwd,sizeof(cwd));
 snprintf(absolute,sizeof(absolute),"%s/FortniteGame/Content/Movies/BrightCalm/LoadingIntroWipe.bk2",cwd);
 check("ABSOLUTE_ENGINE_MOVIE_READ",good(open(absolute,O_RDONLY)));
 snprintf(absolute,sizeof(absolute),"%s/Other/LoadingIntroWipe.bk2",cwd);
 fd=open(absolute,O_RDONLY);check("SAME_BASENAME_OTHER_PATH_UNCHANGED",fd<0 && errno==ENOENT);if(fd>=0)close(fd);
 if(getenv("FNMAC_TEST_EXPECT_REBINDING")) {
  unsigned (*count)(void)=dlsym(RTLD_DEFAULT,"RebindingCalls");
  check("COEXISTENCE_WRAPPER_CALLED",count && count()>0);
 }
 // A baseline invocation deliberately fails the three movie reads.
 (void)fixed;
 return failures?1:0;
}
