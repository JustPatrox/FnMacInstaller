// A sandboxed Catalyst process; only generated synthetic values are used.
#import <Foundation/Foundation.h>
#import <Security/Security.h>
#include <string.h>
static int check(BOOL yes,NSString *name,OSStatus status) {
    printf("%s=%s status=%d\n",name.UTF8String,yes?"PASS":"FAIL",(int)status);
    return yes?0:1;
}
int main(int argc,char **argv) { @autoreleasepool {
    if (argc!=3) return 64;
    NSString *action=@(argv[1]);
    if ([action isEqual:@"home"]) { puts(NSHomeDirectory().fileSystemRepresentation); return 0; }
    if (getenv("FNMAC_SESSION_TEST_WAIT")) getchar();
    NSString *service=[@"local.fnmacinstaller.synthetic-session." stringByAppendingString:@(argv[2])];
    NSData *v1=[@"synthetic-session-value-1" dataUsingEncoding:NSUTF8StringEncoding];
    NSData *v2=[@"synthetic-session-value-2" dataUsingEncoding:NSUTF8StringEncoding];
    NSMutableDictionary *q=[@{(__bridge id)kSecClass:(__bridge id)kSecClassGenericPassword,
        (__bridge id)kSecAttrService:service,(__bridge id)kSecAttrAccount:@"synthetic-account",
        (__bridge id)kSecAttrGeneric:[service dataUsingEncoding:NSUTF8StringEncoding],
        (__bridge id)kSecAttrAccessible:(__bridge id)kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly} mutableCopy];
    if ([action hasPrefix:@"data-"]) {
        q[(__bridge id)kSecAttrService]=[service dataUsingEncoding:NSUTF8StringEncoding];
        q[(__bridge id)kSecAttrAccount]=[@"synthetic-account" dataUsingEncoding:NSUTF8StringEncoding];
        action=[action substringFromIndex:5];
    }
    if ([action hasPrefix:@"local-"]) {
        q[(__bridge id)kSecAttrSynchronizable]=@NO;q[(__bridge id)kSecUseDataProtectionKeychain]=@NO;
        action=[action substringFromIndex:6];
    }
    if ([action isEqual:@"sync"]) {
        q[(__bridge id)kSecAttrSynchronizable]=@YES;q[(__bridge id)kSecValueData]=v1;
        OSStatus s=SecItemAdd((__bridge CFDictionaryRef)q,NULL);return check(s==errSecMissingEntitlement,action,s);
    }
    if ([action isEqual:@"add"] || [action isEqual:@"baseline"] || [action isEqual:@"duplicate"]) {
        q[(__bridge id)kSecValueData]=v1;OSStatus s=SecItemAdd((__bridge CFDictionaryRef)q,NULL);
        if ([action isEqual:@"baseline"]) {printf("BASELINE_ADD_STATUS=%d\n",(int)s);return s==0?0:1;}
        return check(s==([action isEqual:@"duplicate"]?errSecDuplicateItem:0),action,s);
    }
    if ([action isEqual:@"update"]) {OSStatus s=SecItemUpdate((__bridge CFDictionaryRef)q,
        (__bridge CFDictionaryRef)@{(__bridge id)kSecValueData:v2});return check(s==0,action,s);}
    if ([action isEqual:@"delete"]) {OSStatus s=SecItemDelete((__bridge CFDictionaryRef)q);return check(s==0,action,s);}
    if ([action isEqual:@"protected"]) {
        q[(__bridge id)kSecUseDataProtectionKeychain]=@YES;q[(__bridge id)kSecValueData]=v1;
        OSStatus s=SecItemAdd((__bridge CFDictionaryRef)q,NULL);return check(s==errSecMissingEntitlement,action,s);
    }
    if ([action isEqual:@"no-broad-query"]) {
        [q removeObjectForKey:(__bridge id)kSecAttrAccount];q[(__bridge id)kSecValueData]=v1;
        OSStatus s=SecItemAdd((__bridge CFDictionaryRef)q,NULL);return check(s==errSecMissingEntitlement,action,s);
    }
    if ([action isEqual:@"attributes"] || [action isEqual:@"combined"]) {
        BOOL combined=[action isEqual:@"combined"];
        if(combined) {q[(__bridge id)kSecReturnData]=@YES;q[(__bridge id)kSecAttrIsNegative]=@NO;}
        q[(__bridge id)kSecReturnAttributes]=@YES;CFTypeRef out=NULL;OSStatus s=SecItemCopyMatching((__bridge CFDictionaryRef)q,&out);
        NSDictionary *attrs=CFBridgingRelease(out);return check(s==0 && [attrs[(__bridge id)kSecAttrService] isEqual:service] &&
            (combined?[attrs[(__bridge id)kSecValueData] isEqual:v1]:!attrs[(__bridge id)kSecValueData]),action,s);
    }
    if ([action isEqual:@"isolated"]) q[(__bridge id)kSecAttrAccessGroup]=@"synthetic-unrelated-group";
    q[(__bridge id)kSecReturnData]=@YES;q[(__bridge id)kSecMatchLimit]=(__bridge id)kSecMatchLimitOne;
    if ([action isEqual:@"burst"]) {
        for(int i=0;i<100;i++) {
            CFTypeRef result=NULL;OSStatus s=SecItemCopyMatching((__bridge CFDictionaryRef)q,&result);
            NSData *data=CFBridgingRelease(result);
            if(s || ![data isEqual:v1])return check(NO,action,s);
        }
        return check(YES,action,0);
    }
    CFTypeRef out=NULL;OSStatus s=SecItemCopyMatching((__bridge CFDictionaryRef)q,&out);
    NSData *value=CFBridgingRelease(out);
    if ([action isEqual:@"bridge-unavailable"]) return check(s==errSecNotAvailable,action,s);
    if ([action isEqual:@"missing"] || [action isEqual:@"isolated"]) return check(s==errSecItemNotFound,action,s);
    if ([action isEqual:@"read"] || [action isEqual:@"read-updated"])
        return check(s==0 && [value isEqual:([action isEqual:@"read"]?v1:v2)],action,s);
    return 64;
}}
