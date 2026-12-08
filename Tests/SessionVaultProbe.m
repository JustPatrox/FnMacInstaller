// Synthetic encrypted-keychain API fixture: no real credentials or authorization UI.
#import <Foundation/Foundation.h>
#import <Security/Security.h>
static NSMutableDictionary *records;
static unsigned sequence;
static NSString *key(const char *s,UInt32 sl,const char *a,UInt32 al) {
 return [NSString stringWithFormat:@"%@:%@",[[NSString alloc]initWithBytes:s length:sl encoding:NSUTF8StringEncoding],[[NSString alloc]initWithBytes:a length:al encoding:NSUTF8StringEncoding]];
}
static OSStatus mockRead(CFTypeRef l,UInt32 sl,const char *s,UInt32 al,const char *a,UInt32 *n,void **p,SecKeychainItemRef *item) {
 NSString *k=key(s,sl,a,al);NSData *d=records[k];if(!d)return errSecItemNotFound;
 *n=(UInt32)d.length;*p=malloc(*n);memcpy(*p,d.bytes,*n);if(item)*item=(SecKeychainItemRef)CFBridgingRetain(k);return 0;
}
static OSStatus mockAdd(SecKeychainRef c,UInt32 sl,const char *s,UInt32 al,const char *a,UInt32 n,const void *p,SecKeychainItemRef *item) {
 NSString *k=key(s,sl,a,al);if(records[k])return errSecDuplicateItem;records[k]=[NSData dataWithBytes:p length:n];sequence++;if(item)*item=(SecKeychainItemRef)CFBridgingRetain(k);return 0;
}
static OSStatus mockWrite(SecKeychainItemRef item,SecKeychainAttributeList *a,UInt32 n,const void *p) { records[(__bridge NSString *)item]=[NSData dataWithBytes:p length:n];sequence++;return 0; }
static OSStatus mockDelete(SecKeychainItemRef item) { [records removeObjectForKey:(__bridge NSString *)item];sequence++;return 0; }
static OSStatus mockFree(SecKeychainAttributeList *a,void *p){free(p);return 0;}
static OSStatus mockCallback(SecKeychainCallback c,SecKeychainEventMask m,void *p){return 0;}
static OSStatus mockKeychain(SecKeychainItemRef i,SecKeychainRef *c){*c=(SecKeychainRef)CFRetain(CFSTR("fixture"));return 0;}
static OSStatus mockStatus(SecKeychainRef c,SecKeychainStatus *s){*s=kSecUnlockStateStatus;return 0;}
static OSStatus mockAttributes(SecKeychainItemRef item,SecKeychainAttributeInfo *info,SecItemClass *cls,SecKeychainAttributeList **out,UInt32 *length,void **data) {
 SecKeychainAttributeList *a=calloc(1,sizeof(*a));a->count=1;a->attr=calloc(1,sizeof(SecKeychainAttribute));
 NSString *v=info->tag[0]==kSecServiceItemAttr?[(__bridge NSString *)item componentsSeparatedByString:@":"].firstObject:[NSString stringWithFormat:@"%u",sequence];
 NSData *d=[v dataUsingEncoding:NSUTF8StringEncoding];a->attr[0].tag=info->tag[0];a->attr[0].length=(UInt32)d.length;a->attr[0].data=malloc(d.length);memcpy(a->attr[0].data,d.bytes,d.length);*out=a;return 0;
}
static OSStatus mockFreeAttributes(SecKeychainAttributeList *a,void *d){free(a->attr[0].data);free(a->attr);free(a);return 0;}
#define SecKeychainFindGenericPassword mockRead
#define SecKeychainAddGenericPassword mockAdd
#define SecKeychainItemModifyAttributesAndData mockWrite
#define SecKeychainItemDelete mockDelete
#define SecKeychainItemFreeContent mockFree
#define SecKeychainAddCallback mockCallback
#define SecKeychainItemCopyKeychain mockKeychain
#define SecKeychainGetStatus mockStatus
#define SecKeychainItemCopyAttributesAndData mockAttributes
#define SecKeychainItemFreeAttributesAndData mockFreeAttributes
#ifndef SESSION_STORE_SOURCE
#define SESSION_STORE_SOURCE "../Sources/SessionStore.m"
#endif
#include SESSION_STORE_SOURCE
static NSData *wire(id x){return [NSPropertyListSerialization dataWithPropertyList:x format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL];}
static NSDictionary *call(NSString *op,NSString *account,NSData *data,NSData *expected){
 NSMutableDictionary *q=[@{@"schema":@1,@"op":op,@"account":account} mutableCopy];if(data)q[@"data"]=data;if(expected)q[@"expected"]=expected;
 return [NSPropertyListSerialization propertyListWithData:FnMacSessionStoreRequest(wire(q)) options:0 format:NULL error:NULL];
}
static void check(BOOL ok,const char *name){printf("%s=%s\n",name,ok?"PASS":"FAIL");if(!ok)exit(1);}
static NSArray *fixture(NSString *name,NSString *value){
 NSDictionary *a=@{(__bridge id)kSecClass:(__bridge id)kSecClassGenericPassword,(__bridge id)kSecAttrService:@"synthetic.vault",(__bridge id)kSecAttrAccount:name,(__bridge id)kSecValueData:[value dataUsingEncoding:NSUTF8StringEncoding]};
 NSData *idData=wire(@[(__bridge id)kSecClassGenericPassword,@"synthetic.vault",name,@""]);unsigned char hash[CC_SHA256_DIGEST_LENGTH];CC_SHA256(idData.bytes,(CC_LONG)idData.length,hash);NSMutableString *account=NSMutableString.new;
 for(unsigned i=0;i<sizeof(hash);i++)[account appendFormat:@"%02x",hash[i]];
 return @[account,wire(@{@"schema":@1,@"attributes":a})];
}
int main(void){@autoreleasepool{
 NSData *legacy=[@"opaque legacy fixture, never read or modified" dataUsingEncoding:NSUTF8StringEncoding];
 NSString *old=@"local.fnmacinstaller.fortnite.session.v1:sentinel";records=[@{old:legacy} mutableCopy];
 NSArray *a=fixture(@"A",@"first"),*b=fixture(@"B",@"second"),*updated=fixture(@"A",@"updated");
 check([call(@"add",a[0],a[1],nil)[@"status"] intValue]==0,"VAULT_ADD_A");check([call(@"add",b[0],b[1],nil)[@"status"] intValue]==0,"VAULT_ADD_B");
 printf("PHYSICAL_ITEMS_FOR_TWO_IDENTITIES=%lu\n",(unsigned long)(records.count-1));
 check(records.count==2,"ONE_ENCRYPTED_ITEM_FOR_MULTIPLE_IDENTITIES");
 check([call(@"read",a[0],nil,nil)[@"data"] isEqual:a[1]],"IDENTITY_A_READ");check([call(@"read",b[0],nil,nil)[@"data"] isEqual:b[1]],"IDENTITY_B_READ");
 check([call(@"update",a[0],updated[1],a[1])[@"status"] intValue]==0,"VAULT_UPDATE_A");
 check([call(@"update",a[0],a[1],a[1])[@"status"] intValue]==errSecNotAvailable,"STALE_UPDATE_REJECTED");
 check([call(@"read",b[0],nil,nil)[@"data"] isEqual:b[1]],"OTHER_IDENTITY_PRESERVED");
 check([call(@"delete",a[0],nil,updated[1])[@"status"] intValue]==0,"VAULT_DELETE_A");check([call(@"read",b[0],nil,nil)[@"data"] isEqual:b[1]],"DELETE_PRESERVES_OTHER_IDENTITY");
 check([call(@"delete",b[0],nil,b[1])[@"status"] intValue]==0,"VAULT_DELETE_B");
 check(records.count==1 && [records[old] isEqual:legacy],"LEGACY_RECORDS_UNTOUCHED");return 0;
}}
