#import "SessionStore.h"
#import <Security/Security.h>
#import <CommonCrypto/CommonDigest.h>
#include <pthread.h>
#include <stdatomic.h>

#ifndef FNMAC_SESSION_TEST_SERVICE
#define FNMAC_SESSION_TEST_SERVICE "local.fnmacinstaller.fortnite.session.v2"
#endif
static const char *service = FNMAC_SESSION_TEST_SERVICE;
static const char *vaultAccount = "encrypted-vault";
static NSString * const vaultMemo = @"vault-v2";
static OSStatus vaultDenial;

// One authorization covers the encrypted vault, not each virtual identity.
// Cancellation/denial is latched until the next deliberate native launch.
@interface FnMacSessionMemo : NSObject
@property(nonatomic,strong) NSData *data, *stamp;
@property(nonatomic,assign) SecKeychainItemRef item;
@property(nonatomic,assign) SecKeychainRef keychain;
@end
@implementation FnMacSessionMemo
- (void)dealloc { if (_item) CFRelease(_item); if (_keychain) CFRelease(_keychain); }
@end
static NSMutableDictionary<NSString *,FnMacSessionMemo *> *memo;
static pthread_mutex_t memoLock=PTHREAD_MUTEX_INITIALIZER;
static atomic_bool memoDirty;
static BOOL memoEnabled;
static atomic_ullong readCount;
unsigned long long FnMacSessionStoreReadCount(void) { return atomic_load(&readCount); }
static NSData *metadata(SecKeychainItemRef item, SecKeychainAttrType tag, UInt32 format) {
    SecKeychainAttributeInfo info={1,&tag,&format};SecKeychainAttributeList *attributes=NULL;
    OSStatus s=SecKeychainItemCopyAttributesAndData(item,&info,NULL,&attributes,NULL,NULL);
    NSData *result=nil;
    if(s==errSecSuccess && attributes && attributes->count==1)
        result=[NSData dataWithBytes:attributes->attr[0].data length:attributes->attr[0].length];
    if(attributes)SecKeychainItemFreeAttributesAndData(attributes,NULL);
    return result;
}
static OSStatus memoEvent(SecKeychainEvent event, SecKeychainCallbackInfo *info, void *context) { @autoreleasepool {
    if ((event==kSecUpdateEvent || event==kSecDeleteEvent) && info && info->pid==getpid()) return errSecSuccess;
    if (event==kSecUpdateEvent && info && info->item) {
        // Attribute-only inspection: do not decrypt any item or request authorization.
        NSData *name=metadata(info->item,kSecServiceItemAttr,CSSM_DB_ATTRIBUTE_FORMAT_STRING);
        if(name && ![name isEqual:[NSData dataWithBytes:service length:strlen(service)]])return errSecSuccess;
    }
    if(pthread_mutex_trylock(&memoLock)!=0) { atomic_store(&memoDirty,true);return errSecSuccess; }
    [memo removeAllObjects];pthread_mutex_unlock(&memoLock);
    return errSecSuccess;
}}
void FnMacSessionStorePrepare(void) {
    static dispatch_once_t once;
    dispatch_once(&once,^{
        memo=NSMutableDictionary.new;
        SecKeychainEventMask events=kSecLockEventMask|kSecUnlockEventMask|kSecDeleteEventMask|kSecUpdateEventMask|
            kSecPasswordChangedEventMask|kSecDefaultChangedEventMask|(1u<<kSecKeychainListChangedEvent);
        memoEnabled=SecKeychainAddCallback(memoEvent,events,NULL)==errSecSuccess;
    });
}
static void forget(NSString *account) {
    pthread_mutex_lock(&memoLock);[memo removeObjectForKey:account];pthread_mutex_unlock(&memoLock);
}
static FnMacSessionMemo *remembered(NSString *account) {
    if(!memoEnabled)return nil;
    pthread_mutex_lock(&memoLock);
    if(atomic_exchange(&memoDirty,false))[memo removeAllObjects];
    FnMacSessionMemo *entry=memo[account];pthread_mutex_unlock(&memoLock);
    if(!entry)return nil;
    SecKeychainStatus state=0;
    if(SecKeychainGetStatus(entry.keychain,&state)!=errSecSuccess || !(state&kSecUnlockStateStatus) ||
       ![entry.stamp isEqual:metadata(entry.item,kSecModDateItemAttr,CSSM_DB_ATTRIBUTE_FORMAT_TIME_DATE)]) {
        forget(account);return nil;
    }
    return entry;
}
static void remember(NSString *account, NSData *data, SecKeychainItemRef item) {
    if(!memoEnabled || !item)return;
    NSData *stamp=metadata(item,kSecModDateItemAttr,CSSM_DB_ATTRIBUTE_FORMAT_TIME_DATE);
    SecKeychainRef keychain=NULL;
    if(!stamp || SecKeychainItemCopyKeychain(item,&keychain)!=errSecSuccess)return;
    FnMacSessionMemo *entry=FnMacSessionMemo.new;
    entry.data=data;entry.stamp=stamp;entry.item=(SecKeychainItemRef)CFRetain(item);entry.keychain=keychain;
    pthread_mutex_lock(&memoLock);
    if(atomic_exchange(&memoDirty,false))[memo removeAllObjects];
    if(memo.count>=32)[memo removeAllObjects]; // at most 8 MiB of already-authorized envelopes
    memo[account]=entry;pthread_mutex_unlock(&memoLock);
}
static BOOL validAccount(id value) {
    if (![value isKindOfClass:NSString.class] || [value length]!=64) return NO;
    const char *s=[value UTF8String];
    return s && strlen(s)==64 && strspn(s,"0123456789abcdef")==64;
}
static id canonical(id value) {
    return [value isKindOfClass:NSData.class] ? ([[NSString alloc] initWithData:value encoding:NSUTF8StringEncoding] ?: value) : value;
}
static BOOL validEnvelope(NSData *data, NSString *account) {
    if (![data isKindOfClass:NSData.class] || data.length>256*1024) return NO;
    id e=[NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:NULL];
    if (![e isKindOfClass:NSDictionary.class] || ![e[@"schema"] isEqual:@1]) return NO;
    NSDictionary *a=e[@"attributes"];
    if (![a isKindOfClass:NSDictionary.class] || ![a[(__bridge id)kSecClass] isEqual:(__bridge id)kSecClassGenericPassword] ||
        ![a[(__bridge id)kSecValueData] isKindOfClass:NSData.class]) return NO;
    id s=canonical(a[(__bridge id)kSecAttrService]),u=canonical(a[(__bridge id)kSecAttrAccount]);
    if (!([s isKindOfClass:NSString.class] || [s isKindOfClass:NSData.class]) ||
        !([u isKindOfClass:NSString.class] || [u isKindOfClass:NSData.class])) return NO;
    NSArray *identity=@[(__bridge id)kSecClassGenericPassword,s,u,a[(__bridge id)kSecAttrAccessGroup] ?: @""];
    NSData *key=[NSPropertyListSerialization dataWithPropertyList:identity format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    unsigned char hash[CC_SHA256_DIGEST_LENGTH]; CC_SHA256(key.bytes,(CC_LONG)key.length,hash);
    NSMutableString *expected=NSMutableString.new;
    for (unsigned i=0;i<sizeof(hash);i++) [expected appendFormat:@"%02x",hash[i]];
    return [account isEqual:expected];
}
static BOOL validVault(id value) {
    if(![value isKindOfClass:NSDictionary.class] || ![value[@"schema"] isEqual:@2] ||
       ![value[@"entries"] isKindOfClass:NSDictionary.class] || [value[@"entries"] count]>32)return NO;
    for(id account in value[@"entries"])
        if(!validAccount(account) || !validEnvelope(value[@"entries"][account],account))return NO;
    return YES;
}
static OSStatus loadVault(SecKeychainItemRef *item, NSMutableDictionary **entries) {
    if(vaultDenial)return vaultDenial;
    FnMacSessionMemo *cached=remembered(vaultMemo);NSData *data=cached.data;
    SecKeychainItemRef found=cached?(SecKeychainItemRef)CFRetain(cached.item):NULL;
    if(!data) {
        UInt32 length=0;void *bytes=NULL;atomic_fetch_add(&readCount,1);
        OSStatus status=SecKeychainFindGenericPassword(NULL,(UInt32)strlen(service),service,
            (UInt32)strlen(vaultAccount),vaultAccount,&length,&bytes,&found);
        if(status==errSecItemNotFound) { *entries=NSMutableDictionary.new;*item=NULL;return errSecSuccess; }
        if(status!=errSecSuccess)return status;
        if(length>8*1024*1024) { SecKeychainItemFreeContent(NULL,bytes);if(found)CFRelease(found);return errSecDecode; }
        data=[NSData dataWithBytes:bytes length:length];SecKeychainItemFreeContent(NULL,bytes);
    }
    id decoded=[NSPropertyListSerialization propertyListWithData:data options:NSPropertyListImmutable format:NULL error:NULL];
    if(!validVault(decoded)) { if(found)CFRelease(found);return errSecDecode; }
    remember(vaultMemo,data,found);*item=found;*entries=[decoded[@"entries"] mutableCopy];return errSecSuccess;
}
static OSStatus saveVault(NSMutableDictionary *entries,SecKeychainItemRef item) {
    if(entries.count==0) { OSStatus s=item?SecKeychainItemDelete(item):errSecSuccess;forget(vaultMemo);return s; }
    NSDictionary *vault=@{@"schema":@2,@"entries":entries};
    if(!validVault(vault))return errSecParam;
    NSData *data=[NSPropertyListSerialization dataWithPropertyList:vault format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
    if(!data || data.length>8*1024*1024)return errSecAllocate;
    OSStatus status;SecKeychainItemRef created=NULL;
    if(item)status=SecKeychainItemModifyAttributesAndData(item,NULL,(UInt32)data.length,data.bytes);
    else status=SecKeychainAddGenericPassword(NULL,(UInt32)strlen(service),service,
        (UInt32)strlen(vaultAccount),vaultAccount,(UInt32)data.length,data.bytes,&created);
    if(status==errSecSuccess)remember(vaultMemo,data,item?:created);else forget(vaultMemo);
    if(created)CFRelease(created);return status;
}
NSData *FnMacSessionStoreRequest(NSData *request) { @autoreleasepool {
    FnMacSessionStorePrepare();
    OSStatus status=errSecParam;NSData *returned=nil;
    id q=request.length<=600*1024 ? [NSPropertyListSerialization propertyListWithData:request options:NSPropertyListImmutable format:NULL error:NULL] : nil;
    if ([q isKindOfClass:NSDictionary.class] && [q[@"schema"] isEqual:@1] && validAccount(q[@"account"])) {
        NSString *account=q[@"account"],*op=q[@"op"];NSData *data=q[@"data"],*expected=q[@"expected"];
        BOOL reading=[op isEqual:@"read"],adding=[op isEqual:@"add"],updating=[op isEqual:@"update"],deleting=[op isEqual:@"delete"];
        BOOL valid=(reading || adding || updating || deleting) && (!(adding||updating) || validEnvelope(data,account)) &&
            (!(updating||deleting) || ([expected isKindOfClass:NSData.class] && expected.length<=256*1024));
        if(valid) {
            // Keep fresh expected-value checks for writes, including other virtual
            // identities. This vault belongs to the native process, not the game.
            if(!reading)forget(vaultMemo);
            SecKeychainItemRef item=NULL;NSMutableDictionary *entries=nil;
            status=loadVault(&item,&entries);
            if(status==errSecSuccess) {
                NSData *current=entries[account];
                if(reading) { status=current?errSecSuccess:errSecItemNotFound;returned=current; }
                else if(adding && current)status=errSecDuplicateItem;
                else if(!adding && !current)status=errSecItemNotFound;
                else if(!adding && ![current isEqual:expected])status=errSecNotAvailable;
                else if(adding && entries.count>=32)status=errSecAllocate;
                else { if(deleting)[entries removeObjectForKey:account];else entries[account]=data;status=saveVault(entries,item); }
            }
            if(item)CFRelease(item);
            if(status==errSecUserCanceled || status==errSecAuthFailed || status==errSecInteractionNotAllowed)vaultDenial=status;
        }
    }
    NSMutableDictionary *reply=[@{@"schema":@1,@"status":@(status)} mutableCopy];
    if (status==errSecSuccess && returned) reply[@"data"]=returned;
    return [NSPropertyListSerialization dataWithPropertyList:reply format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
}}
