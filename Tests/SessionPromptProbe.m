// Deterministic synthetic regression: no real keychain data or authorization UI.
#import <Foundation/Foundation.h>
#import <Security/Security.h>
static int reads;
static OSStatus originalAdd(CFDictionaryRef q,CFTypeRef *out){return errSecMissingEntitlement;}
static OSStatus originalCopy(CFDictionaryRef q,CFTypeRef *out){return errSecMissingEntitlement;}
static OSStatus originalUpdate(CFDictionaryRef q,CFDictionaryRef a){return errSecMissingEntitlement;}
static OSStatus originalDelete(CFDictionaryRef q){return errSecMissingEntitlement;}
static OSStatus countedRead(CFTypeRef list,UInt32 sl,const char *s,UInt32 al,const char *a,UInt32 *l,void **p,SecKeychainItemRef *item){reads++;return errSecUserCanceled;}
#define SecItemAdd originalAdd
#define SecItemCopyMatching originalCopy
#define SecItemUpdate originalUpdate
#define SecItemDelete originalDelete
#define SecKeychainFindGenericPassword countedRead
BOOL FnMacIsCompatibilityProcess(void){return YES;}
#ifndef SESSION_SOURCE
#define SESSION_SOURCE "../Sources/SessionCompat.m"
#endif
#include SESSION_SOURCE
int main(void){@autoreleasepool{
    unsetenv("FNMAC_SESSION_CHANNEL");unsetenv("FNMAC_SESSION_HOST_PID");
    NSDictionary *q=@{(__bridge id)kSecClass:(__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService:@"synthetic.prompt-loop",(__bridge id)kSecAttrAccount:@"synthetic",(__bridge id)kSecReturnData:@YES};
    for(int i=0;i<100;i++)copy((__bridge CFDictionaryRef)q,NULL);
    printf("GAME_KEYCHAIN_AUTHORIZATION_CALLS=%d\n",reads);
    puts(reads==0?"NO_GAME_AUTHORIZATION_LOOP=PASS":"NO_GAME_AUTHORIZATION_LOOP=FAIL");
    return reads==0?0:1;
}}
