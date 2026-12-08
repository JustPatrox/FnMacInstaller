#import <Foundation/Foundation.h>
static NSString *fixtureHome;
static NSString *testHome(void) { return fixtureHome; }
#define NSHomeDirectory testHome
#include "../Sources/SessionDiscovery.m"
int main(int argc,char **argv){@autoreleasepool{
 if(argc!=2)return 64;fixtureHome=@(argv[1]);FnMacSessionPublishHome();
 char byte;return read(STDIN_FILENO,&byte,1)==1?0:1;
}}
