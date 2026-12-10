// Entirely private filesystem fixture; never touches a real game container.
#import <Foundation/Foundation.h>
static NSString *fixtureUser, *fixtureGame;
static NSString *testHome(void){return fixtureGame;}
@interface NSFileManager (FixtureRoot)
-(NSURL *)fixtureRootDirectory;
@end
@implementation NSFileManager (FixtureRoot)
-(NSURL *)fixtureRootDirectory {return [NSURL fileURLWithPath:fixtureUser isDirectory:YES];}
@end
#define NSHomeDirectory testHome
#define homeDirectoryForCurrentUser fixtureRootDirectory
#ifndef DISCOVERY_SOURCE
#define DISCOVERY_SOURCE "../Sources/SessionDiscovery.m"
#endif
#include DISCOVERY_SOURCE
#undef NSHomeDirectory
#undef homeDirectoryForCurrentUser
int main(void){@autoreleasepool{
 fixtureUser=[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
 NSString *container=[fixtureUser stringByAppendingPathComponent:@"Library/Containers/com.epicgames.FortniteGame"];
 fixtureGame=[container stringByAppendingPathComponent:@"Data"];
 NSFileManager *fm=NSFileManager.defaultManager;
 [fm createDirectoryAtPath:fixtureGame withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions:@0700} error:nil];
 setenv("FNMAC_SESSION_CHANNEL","acdef0123456",1);FnMacSessionPublishHome();
 NSURL *found=FnMacSessionDiscoverHome(@"acdef0123456",getpid());
 BOOL okay=[found.path isEqualToString:fixtureGame];
 printf("NAMED_CONTAINER_WITHOUT_METADATA=%s\n",okay?"PASS":"FAIL");
 BOOL wrong=FnMacSessionDiscoverHome(@"bad",getpid())==nil && FnMacSessionDiscoverHome(@"acdef0123456",getpid()+1)==nil;
 [fm removeItemAtPath:fixtureGame error:nil];[fm createSymbolicLinkAtPath:fixtureGame withDestinationPath:NSTemporaryDirectory() error:nil];
 BOOL link=FnMacSessionDiscoverHome(@"acdef0123456",getpid())==nil;
 printf("INVALID_CHANNEL_OR_PID=%s SYMLINK_DATA=%s\n",wrong?"REJECTED":"FAIL",link?"REJECTED":"FAIL");
 [fm removeItemAtPath:fixtureUser error:nil];
 return okay&&wrong&&link?0:1;
}}
