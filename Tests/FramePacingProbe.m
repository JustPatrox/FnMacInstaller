#import "../Sources/FramePacing.h"
#include <sys/stat.h>
#include <unistd.h>
static void check(BOOL ok,const char *name){printf("%s=%s\n",name,ok?"PASS":"FAIL");if(!ok)exit(1);}
static NSData *bytes(NSString *s){return [s dataUsingEncoding:NSUTF8StringEncoding];}
static NSString *paced(NSString *s){return [[NSString alloc]initWithData:FnMacPacedConfiguration(bytes(s),NULL) encoding:NSUTF8StringEncoding];}
int main(int argc,const char **argv){@autoreleasepool{
 if(argc==3 && !strcmp(argv[1],"--apply")) {
  NSError *error=nil;NSInteger r=FnMacPrepareFramePacing([NSURL fileURLWithPath:@(argv[2])],&error);
  printf("FRAME_PACING_%s\n",r<0?"FAILED":r?"UPDATED":"UNCHANGED");return r<0?1:0;
 }
 NSString *section=@"[/Script/FortniteGame.FortGameUserSettings]\n";
 check(!FnMacFramePacingEnabled(@"com.epicgames.FortniteGame",NULL),"PACING_OLDER_LAUNCHER_NO_LONGER_FORCES_VSYNC");
 check(!FnMacFramePacingEnabled(@"com.epicgames.FortniteGame","1"),"PACING_OLD_EXPLICIT_ENABLE_IGNORED");
 check(!FnMacFramePacingEnabled(@"com.epicgames.FortniteGame","0"),"PACING_EXPLICIT_OPT_OUT");
 check(!FnMacFramePacingEnabled(@"test.fixture","1"),"PACING_OTHER_PROCESSES_UNCHANGED");
 NSString *input=[section stringByAppendingString:@"bUseVSync=False\nFrontendFrameRateLimit=120\nFrameRateLimit=144.000000\nsg.TextureQuality=3\n[Other]\nbUseVSync=False\n"];
 NSString *expected=[section stringByAppendingString:@"bUseVSync=True\nFrontendFrameRateLimit=60\nFrameRateLimit=144.000000\nsg.TextureQuality=3\n[Other]\nbUseVSync=False\n"];
 check([paced(input)isEqualToString:expected],"PACING_ONLY_TARGET_SECTION_TWO_KEYS");
 check([paced(expected)isEqualToString:expected],"PACING_IDEMPOTENT");
 NSString *lower=[section stringByAppendingString:@"bUseVSync=True\nFrontendFrameRateLimit=30\n"];
 check([paced(lower)isEqualToString:lower],"PACING_LOWER_LOBBY_CAP_PRESERVED");
 check([paced([section stringByAppendingString:@"FrontendFrameRateLimit=0\n"])containsString:@"FrontendFrameRateLimit=60"],"PACING_UNLIMITED_LOBBY_CAPPED");
 check([paced(@"[Other]\nKey=Value\n")containsString:@"bUseVSync=True\nFrontendFrameRateLimit=60\n"],"PACING_MISSING_SECTION_INSERTED");
 check([paced([input stringByReplacingOccurrencesOfString:@"\n" withString:@"\r\n"])isEqualToString:[expected stringByReplacingOccurrencesOfString:@"\n" withString:@"\r\n"]],"PACING_CRLF_PRESERVED");
 check(!FnMacPacedConfiguration(bytes([section stringByAppendingString:@"bUseVSync=False\nbUseVSync=True\n"]),NULL),"PACING_DUPLICATE_KEYS_REJECTED");
 check(!FnMacPacedConfiguration(bytes([section stringByAppendingString:section]),NULL),"PACING_DUPLICATE_SECTIONS_REJECTED");
 check(!FnMacPacedConfiguration(bytes([section stringByAppendingString:@"FrontendFrameRateLimit=nan\n"]),NULL),"PACING_INVALID_LIMIT_REJECTED");
 check(!FnMacPacedConfiguration([NSMutableData dataWithLength:1048577],NULL),"PACING_OVERSIZED_CONFIG_REJECTED");
 NSURL *dir=[NSURL fileURLWithPath:[NSTemporaryDirectory()stringByAppendingPathComponent:NSUUID.UUID.UUIDString] isDirectory:YES];
 [NSFileManager.defaultManager createDirectoryAtURL:dir withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700} error:nil];
 NSURL *file=[dir URLByAppendingPathComponent:@"GameUserSettings.ini"],*backup=[dir URLByAppendingPathComponent:@".fnmac-pacing-v1.original"];
 check(FnMacPrepareFramePacing(file,NULL)==0 && ![NSFileManager.defaultManager fileExistsAtPath:file.path],"PACING_FRESH_PROFILE_NOT_CREATED_OR_POLLED");
 [bytes(input)writeToURL:file atomically:YES];chmod(file.fileSystemRepresentation,0600);
 check(FnMacPrepareFramePacing(file,NULL)==1,"PACING_REAL_FILE_UPDATED");
 check([[NSData dataWithContentsOfURL:backup]isEqual:bytes(input)],"PACING_EXACT_ORIGINAL_BACKED_UP");
 check([[NSData dataWithContentsOfURL:file]isEqual:bytes(expected)],"PACING_REAL_FILE_CONTENTS_VERIFIED");
 check(FnMacPrepareFramePacing(file,NULL)==0,"PACING_NO_REDUNDANT_WRITES");
 struct stat s;stat(file.fileSystemRepresentation,&s);check((s.st_mode&0777)==0600,"PACING_PERMISSIONS_PRESERVED");
 NSURL *link=[dir URLByAppendingPathComponent:@"link.ini"];
 symlink(file.fileSystemRepresentation,link.fileSystemRepresentation);
 check(FnMacPrepareFramePacing(link,NULL)<0,"PACING_SYMLINK_REJECTED");
 [bytes(input)writeToURL:file atomically:YES];[NSFileManager.defaultManager removeItemAtURL:backup error:nil];symlink(file.fileSystemRepresentation,backup.fileSystemRepresentation);
 check(FnMacPrepareFramePacing(file,NULL)<0,"PACING_BACKUP_SYMLINK_REJECTED");
 check([[NSData dataWithContentsOfURL:file]isEqual:bytes(input)],"PACING_REJECTED_UPDATE_PRESERVES_ORIGINAL");
 [NSFileManager.defaultManager removeItemAtURL:dir error:nil];
 puts("FRAME_PACING_GUARDS=PASS");return 0;
}}
