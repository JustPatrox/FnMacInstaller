#import <Foundation/Foundation.h>
#import <Security/Security.h>
static int reads;
static OSStatus countedRead(CFTypeRef list,UInt32 sl,const char *s,UInt32 al,const char *a,UInt32 *l,void **p,SecKeychainItemRef *item){reads++;return errSecUserCanceled;}
#define SecKeychainFindGenericPassword countedRead
#include "../Sources/SessionStore.m"
int main(void){@autoreleasepool{
    NSDictionary *q=@{@"schema":@1,@"op":@"read",@"account":[@"" stringByPaddingToLength:64 withString:@"a" startingAtIndex:0]};
    NSData *request=[NSPropertyListSerialization dataWithPropertyList:q format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    for(int i=0;i<100;i++){
        NSMutableDictionary *other=[q mutableCopy];other[@"account"]=[NSString stringWithFormat:@"%064x",i+1];
        request=[NSPropertyListSerialization dataWithPropertyList:other format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
        NSData *reply=FnMacSessionStoreRequest(request);
        NSDictionary *r=[NSPropertyListSerialization propertyListWithData:reply options:0 format:NULL error:NULL];
        if([r[@"status"] intValue]!=errSecUserCanceled)return 2;
    }
    printf("NATIVE_AUTHORIZATION_CALLS_AFTER_CANCEL=%d\n",reads);
    puts(reads==1?"CANCEL_DOES_NOT_REPROMPT=PASS":"CANCEL_DOES_NOT_REPROMPT=FAIL");
    return reads==1?0:1;
}}
