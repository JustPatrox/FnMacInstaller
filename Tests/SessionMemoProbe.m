// Fully synthetic Security backend: no credentials, real keychain items or UI.
#import <Foundation/Foundation.h>
#import <Security/Security.h>
static int reads;
static BOOL unlocked=YES;
static NSData *stored;
static const char *modified="20261207230000Z";
static OSStatus mockRead(CFTypeRef list,UInt32 sl,const char *s,UInt32 al,const char *a,UInt32 *length,void **data,SecKeychainItemRef *item) {
    reads++;if(!unlocked)return errSecInteractionNotAllowed;
    *length=(UInt32)stored.length;*data=malloc(*length);memcpy(*data,stored.bytes,*length);
    if(item)*item=(SecKeychainItemRef)CFRetain(CFSTR("synthetic-item"));return errSecSuccess;
}
static OSStatus mockFree(SecKeychainAttributeList *a,void *p){free(p);return errSecSuccess;}
static OSStatus mockCallback(SecKeychainCallback cb,SecKeychainEventMask events,void *context){return errSecSuccess;}
static OSStatus mockKeychain(SecKeychainItemRef item,SecKeychainRef *keychain){*keychain=(SecKeychainRef)CFRetain(CFSTR("synthetic-keychain"));return errSecSuccess;}
static OSStatus mockStatus(SecKeychainRef keychain,SecKeychainStatus *state){*state=unlocked?kSecUnlockStateStatus:0;return errSecSuccess;}
static OSStatus mockAttributes(SecKeychainItemRef item,SecKeychainAttributeInfo *info,SecItemClass *cls,SecKeychainAttributeList **out,UInt32 *length,void **data) {
    SecKeychainAttributeList *a=calloc(1,sizeof(*a));a->count=1;a->attr=calloc(1,sizeof(SecKeychainAttribute));
    const char *value=info->tag[0]==kSecServiceItemAttr?"local.fnmacinstaller.fortnite.session.v2":modified;
    a->attr[0].tag=info->tag[0];a->attr[0].length=(UInt32)strlen(value);a->attr[0].data=strdup(value);*out=a;return errSecSuccess;
}
static OSStatus mockFreeAttributes(SecKeychainAttributeList *a,void *data){free(a->attr[0].data);free(a->attr);free(a);return errSecSuccess;}
#define SecKeychainFindGenericPassword mockRead
#define SecKeychainItemFreeContent mockFree
#define SecKeychainAddCallback mockCallback
#define SecKeychainItemCopyKeychain mockKeychain
#define SecKeychainGetStatus mockStatus
#define SecKeychainItemCopyAttributesAndData mockAttributes
#define SecKeychainItemFreeAttributesAndData mockFreeAttributes
#include "../Sources/SessionStore.m"
static NSData *wire(id q){return [NSPropertyListSerialization dataWithPropertyList:q format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];}
static NSDictionary *call(NSDictionary *q){return [NSPropertyListSerialization propertyListWithData:FnMacSessionStoreRequest(wire(q)) options:0 format:NULL error:NULL];}
static void check(BOOL ok,const char *name){printf("%s=%s\n",name,ok?"PASS":"FAIL");if(!ok)exit(1);}
int main(void){@autoreleasepool{
    NSDictionary *a=@{(__bridge id)kSecClass:(__bridge id)kSecClassGenericPassword,(__bridge id)kSecAttrService:@"synthetic.memo",(__bridge id)kSecAttrAccount:@"synthetic",(__bridge id)kSecValueData:[@"synthetic-value" dataUsingEncoding:NSUTF8StringEncoding]};
    NSData *envelope=wire(@{@"schema":@1,@"attributes":a});
    NSData *identity=wire((id)@[(__bridge id)kSecClassGenericPassword,@"synthetic.memo",@"synthetic",@""]);
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];CC_SHA256(identity.bytes,(CC_LONG)identity.length,digest);
    NSMutableString *account=NSMutableString.new;for(unsigned i=0;i<sizeof(digest);i++)[account appendFormat:@"%02x",digest[i]];
    stored=wire(@{@"schema":@2,@"entries":@{account:envelope}});
    NSDictionary *q=@{@"schema":@1,@"op":@"read",@"account":account};
    BOOL same=YES;for(int i=0;i<100;i++){NSDictionary *r=call(q);same=same && [r[@"status"] intValue]==0 && [r[@"data"] isEqual:envelope];}
    check(same,"AUTHORIZED_READS_RETURN_EXPECTED_VALUE");
    printf("SUCCESSFUL_DECRYPTS_FOR_100_READS=%d\n",reads);check(reads==1,"AUTHORIZED_VALUE_REUSED_IN_MEMORY");
    modified="20261207230100Z";
    check([call(q)[@"status"] intValue]==0 && reads==2,"STORAGE_MODIFICATION_INVALIDATES_MEMO");
    unlocked=NO;memoEvent(kSecLockEvent,NULL,NULL);
    NSDictionary *locked=call(q);
    check([locked[@"status"] intValue]==errSecInteractionNotAllowed && !locked[@"data"] && reads==3,"LOCKED_KEYCHAIN_NEVER_RETURNS_MEMO");
    int before=reads;
    for(NSDictionary *bad in @[@{@"schema":@2,@"op":@"read",@"account":account},@{@"schema":@1,@"op":@"read",@"account":@"bad"},@{@"schema":@1,@"op":@"arbitrary",@"account":[@"" stringByPaddingToLength:64 withString:@"b" startingAtIndex:0]}])
        check([call(bad)[@"status"] intValue]==errSecParam,"MALFORMED_REQUEST_REJECTED");
    check(reads==before,"MALFORMED_REQUESTS_HAVE_NO_KEYCHAIN_ACCESS");return 0;
}}
