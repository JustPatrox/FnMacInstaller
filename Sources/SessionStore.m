#import "SessionStore.h"
#import <Security/Security.h>
#import <CommonCrypto/CommonDigest.h>
#include <pthread.h>
#include <stdatomic.h>

static const char *service = "local.fnmacinstaller.fortnite.session.v1";
// A denied/cancelled access is not an invitation to present the same dialog again.
// This process-local latch resets only on a deliberate new launcher session.
static NSMutableDictionary<NSString *,NSNumber *> *denials;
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
static OSStatus find(NSString *account, SecKeychainItemRef *item, NSData **out) {
    FnMacSessionMemo *cached=remembered(account);
    if(cached) {
        if(item)*item=(SecKeychainItemRef)CFRetain(cached.item);
        if(out)*out=cached.data;
        return errSecSuccess;
    }
    UInt32 length=0;void *bytes=NULL;
    SecKeychainItemRef found=NULL;
    atomic_fetch_add(&readCount,1);
    OSStatus status=SecKeychainFindGenericPassword(NULL,(UInt32)strlen(service),service,
        (UInt32)strlen(account.UTF8String),account.UTF8String,&length,&bytes,&found);
    if (status!=errSecSuccess) return status;
    if(length>256*1024) { SecKeychainItemFreeContent(NULL,bytes);if(found)CFRelease(found);return errSecDecode; }
    NSData *data=[NSData dataWithBytes:bytes length:length];
    SecKeychainItemFreeContent(NULL,bytes);
    if (!validEnvelope(data,account)) { if(found)CFRelease(found);return errSecDecode; }
    remember(account,data,found);
    if(item)*item=found;else if(found)CFRelease(found);
    if (out) *out=data;
    return errSecSuccess;
}
NSData *FnMacSessionStoreRequest(NSData *request) { @autoreleasepool {
    FnMacSessionStorePrepare();
    OSStatus status=errSecParam;NSData *returned=nil;
    id q=request.length<=600*1024 ? [NSPropertyListSerialization propertyListWithData:request options:NSPropertyListImmutable format:NULL error:NULL] : nil;
    if ([q isKindOfClass:NSDictionary.class] && [q[@"schema"] isEqual:@1] && validAccount(q[@"account"])) {
        NSString *account=q[@"account"],*op=q[@"op"];NSData *data=q[@"data"],*expected=q[@"expected"];
        if (!denials) denials=NSMutableDictionary.new;
        if (denials[account]) status=denials[account].intValue;
        else if (denials.count>=64) status=errSecUserCanceled;
        else if ([op isEqual:@"add"] && validEnvelope(data,account)) {
            SecKeychainItemRef item=NULL;
            status=SecKeychainAddGenericPassword(NULL,(UInt32)strlen(service),service,
                (UInt32)strlen(account.UTF8String),account.UTF8String,(UInt32)data.length,data.bytes,&item);
            if(status==errSecSuccess)remember(account,data,item);
            if(item)CFRelease(item);
        } else if ([op isEqual:@"read"]) {
            status=find(account,NULL,&returned);
        } else if (([op isEqual:@"update"] || [op isEqual:@"delete"]) && [expected isKindOfClass:NSData.class] && expected.length<=256*1024) {
            SecKeychainItemRef item=NULL;NSData *current=nil;
            forget(account); // expected-value checks must use freshly read storage
            status=find(account,&item,&current);
            if (status==errSecSuccess) {
                if (![current isEqual:expected]) status=errSecNotAvailable; // concurrent modification; never overwrite it
                else if ([op isEqual:@"delete"]) { status=SecKeychainItemDelete(item);forget(account); }
                else if (validEnvelope(data,account)) {
                    status=SecKeychainItemModifyAttributesAndData(item,NULL,(UInt32)data.length,data.bytes);
                    if(status==errSecSuccess)remember(account,data,item);else forget(account);
                }
                else status=errSecParam;
            }
            if (item) CFRelease(item);
        }
        if (status==errSecUserCanceled || status==errSecAuthFailed || status==errSecInteractionNotAllowed)
            denials[account]=@(status);
    }
    NSMutableDictionary *reply=[@{@"schema":@1,@"status":@(status)} mutableCopy];
    if (status==errSecSuccess && returned) reply[@"data"]=returned;
    return [NSPropertyListSerialization dataWithPropertyList:reply format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];
}}
