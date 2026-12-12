#import <Foundation/Foundation.h>
#include <fcntl.h>
#include <unistd.h>
static NSString *fixtureHome;
static BOOL fixtureAllowed=YES;
static NSString *testHome(void){return fixtureHome;}
BOOL FnMacIsCompatibilityProcess(void){return fixtureAllowed;}
@interface FNFTestTask:NSObject
@property NSHTTPURLResponse *response;
@end
@implementation FNFTestTask
@end
@interface FAppleHttpResponseDelegate:NSObject
@property NSMutableData *received;
@property NSMutableArray *events;
@property NSError *seenError;
-(void)URLSession:(id)session dataTask:(id)task didReceiveData:(NSData *)data;
-(void)URLSession:(id)session task:(id)task didCompleteWithError:(NSError *)error;
@end
@implementation FAppleHttpResponseDelegate
-(instancetype)init{if((self=[super init])){_received=NSMutableData.data;_events=NSMutableArray.new;}return self;}
-(void)URLSession:(id)session dataTask:(id)task didReceiveData:(NSData *)data{[self.received appendData:data];[self.events addObject:@"data"];}
-(void)URLSession:(id)session task:(id)task didCompleteWithError:(NSError *)error{self.seenError=error;[self.events addObject:@"complete"];}
@end
#define NSHomeDirectory testHome
#import "../Sources/FestivalDefaults.m"
#undef NSHomeDirectory
static int failed;
static void check(BOOL value,const char *name){printf("%s=%s\n",name,value?"PASS":"FAIL");if(!value)failed=1;}
static NSData *header(void) {
    NSMutableData *d=NSMutableData.data;fnfAppendU32(d,0xa2189de9);fnfAppendU32(d,522);fnfAppendU32(d,1018);
    uint8_t engine[10]={6};[d appendBytes:engine length:10];[d appendData:fnfEncodedString(@"++Fortnite+Release-44.00")];fnfAppendU32(d,95);
    uint8_t flags[2]={1,3};[d appendBytes:flags length:2];fnfAppendU32(d,0);uint8_t zero=0;[d appendBytes:&zero length:1];return d;
}
static NSData *number(uint32_t n){NSMutableData *d=NSMutableData.data;fnfAppendU32(d,n);return d;}
static NSData *pilgrim(NSString *value,BOOL duplicate) {
    NSMutableData *d=[header() mutableCopy];
    if(value)[d appendData:fnfNewTag(@"MobileGameplayOrientationMode",fnfOrientationType(),fnfEncodedString(value))];
    [d appendData:fnfNewTag(@"TrackSpeedMultiplier",fnfLeaf(@"FloatProperty"),number(0x3fa00000))];
    if(duplicate)[d appendData:fnfNewTag(@"MobileGameplayOrientationMode",fnfOrientationType(),fnfEncodedString(value))];
    [d appendData:fnfEncodedString(@"None")];[d appendData:[@"opaque-footer" dataUsingEncoding:NSUTF8StringEncoding]];return d;
}
static NSData *partition(NSString *name,NSData *inner) {
    NSMutableData *d=NSMutableData.data;[d appendData:fnfNewTag(@"PartitionVersion",fnfLeaf(@"IntProperty"),number(0))];
    [d appendData:fnfNewTag(@"ResolvingPartitionName",fnfLeaf(@"NameProperty"),fnfEncodedString(name))];
    NSMutableData *payload=[number((uint32_t)inner.length)mutableCopy];[payload appendData:inner];
    [d appendData:fnfNewTag(@"PartitionContents",@[@"ArrayProperty",@[fnfLeaf(@"ByteProperty")]],payload)];[d appendData:fnfEncodedString(@"None")];return d;
}
static NSData *archive(NSString *orientation,BOOL includePilgrim,BOOL duplicate) {
    NSMutableData *array=[number(includePilgrim?2:1)mutableCopy];
    [array appendData:partition(@"OtherPartition",pilgrim(@"EMobileGameplayOrientationMode::Portrait",NO))];
    if(includePilgrim)[array appendData:partition(@"PilgrimPartition",pilgrim(orientation,duplicate))];
    NSArray *type=@[@"ArrayProperty",@[@[@"StructProperty",@[@[@"FortClientSettingRecordPartitionSchema",@[fnfLeaf(@"/Script/FortniteGame")]]]]]];
    NSMutableData *d=[header()mutableCopy];[d appendData:fnfNewTag(@"SettingRecordPartitionSchemas",type,array)];[d appendData:fnfEncodedString(@"None")];
    [d appendData:[@"bUseVSync=False\nFrameRateLimit=120\nopaque-input-bindings" dataUsingEncoding:NSUTF8StringEncoding]];return d;
}
static NSData *compressed(NSData *native) {
    NSMutableData *d=[NSMutableData dataWithBytes:"ECFD" length:4];fnfAppendU32(d,63001);fnfAppendU32(d,1);fnfAppendU32(d,(uint32_t)native.length);
    uLongf size=compressBound(native.length);NSMutableData *payload=[NSMutableData dataWithLength:size];compress2(payload.mutableBytes,&size,native.bytes,native.length,Z_DEFAULT_COMPRESSION);payload.length=size;[d appendData:payload];return d;
}
static NSData *readDescriptor(int descriptor) {
    NSMutableData *d=NSMutableData.data;uint8_t buffer[4096];ssize_t n;while((n=read(descriptor,buffer,sizeof(buffer)))>0)[d appendBytes:buffer length:(NSUInteger)n];return d;
}
static FNFTestTask *task(NSInteger code) {
    FNFTestTask *t=FNFTestTask.new;t.response=[[NSHTTPURLResponse alloc]initWithURL:[NSURL URLWithString:@"https://example.invalid/settings"]statusCode:code HTTPVersion:@"HTTP/1.1" headerFields:@{@"Content-Length":@"123"}];return t;
}
static NSData *unpack(NSData *data) {
    if(data.length<16)return nil;NSUInteger offset=12;uLongf size=fnfU32(data,&offset);if(size>FNFMaximum)return nil;
    NSMutableData *out=[NSMutableData dataWithLength:size];if(uncompress(out.mutableBytes,&size,(const Bytef *)data.bytes+16,data.length-16)!=Z_OK)return nil;out.length=size;return out;
}
int main(int argc,const char **argv){@autoreleasepool{
    fixtureHome=argc>1?@(argv[1]):[NSTemporaryDirectory()stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    NSString *path=[fixtureHome stringByAppendingPathComponent:@"Documents/FortniteGame/Saved/Cloud/fixture/ClientSettingsIOS.Sav"];
    [NSFileManager.defaultManager createDirectoryAtPath:path.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
    NSData *portrait=archive(@"EMobileGameplayOrientationMode::Portrait",YES,NO),*landscape=archive(@"EMobileGameplayOrientationMode::Landscape",YES,NO);
    if(argc>2 && (!strcmp(argv[2],"--emit") || !strcmp(argv[2],"--emit-http"))){[(!strcmp(argv[2],"--emit-http")?compressed(portrait):portrait) writeToFile:path atomically:YES];return 0;}
    BOOL changed=NO;NSData *updated=FnMacFestivalLandscapeConfiguration(portrait,&changed);
    check(changed && [updated isEqual:landscape],"PORTRAIT_TO_LANDSCAPE_OTHER_PARTITIONS_AND_VSYNC_UNCHANGED");
    updated=FnMacFestivalLandscapeConfiguration(landscape,&changed);check(!changed && [updated isEqual:landscape],"EXISTING_LANDSCAPE_BYTE_EXACT");
    NSData *missing=archive(nil,YES,NO);updated=FnMacFestivalLandscapeConfiguration(missing,&changed);
    check(changed && updated && FnMacFestivalLandscapeConfiguration(updated,NULL),"ABSENT_ORIENTATION_GETS_NATIVE_ENUM_PROPERTY");
    NSData *noPartition=archive(nil,NO,NO);updated=FnMacFestivalLandscapeConfiguration(noPartition,&changed);
    check(changed && updated && FnMacFestivalLandscapeConfiguration(updated,NULL),"NEW_PROFILE_GETS_PILGRIM_PARTITION");
    NSData *packed=compressed(portrait);updated=FnMacFestivalLandscapeConfiguration(packed,&changed);
    NSUInteger at=12;uint32_t length=updated?fnfU32(updated,&at):0;NSMutableData *unpacked=[NSMutableData dataWithLength:length];uLongf out=length;
    BOOL valid=updated && uncompress(unpacked.mutableBytes,&out,(const Bytef *)updated.bytes+16,updated.length-16)==Z_OK;
    check(changed && valid && [unpacked isEqual:landscape],"COMPRESSED_CLOUD_ARCHIVE_AND_LENGTHS_VALID");
    NSData *second=FnMacFestivalLandscapeConfiguration(updated,&changed);check(!changed && [second isEqual:updated],"COMPRESSED_ALREADY_LANDSCAPE_BYTE_EXACT");
    check(!FnMacFestivalLandscapeConfiguration(archive(@"Unknown",YES,NO),NULL),"UNKNOWN_ENUM_FAILS_WITHOUT_EDIT");
    check(!FnMacFestivalLandscapeConfiguration(archive(@"EMobileGameplayOrientationMode::Portrait",YES,YES),NULL),"DUPLICATE_ORIENTATION_REJECTED");
    NSUInteger schemaOffset=fnfBody(portrait);FNFTag *schema=fnfTag(portrait,&schemaOffset,portrait.length);BOOL truncatedRejected=YES;
    for(NSUInteger n=0;n<NSMaxRange(schema.range);n+=17)if(FnMacFestivalLandscapeConfiguration([portrait subdataWithRange:NSMakeRange(0,n)],NULL)){truncatedRejected=NO;break;}
    check(truncatedRejected,"TRUNCATED_SETTINGS_PARTITIONS_REJECTED");
    NSMutableData *bad=[portrait mutableCopy];fnfPutU32(bad,8,5000);check(!FnMacFestivalLandscapeConfiguration(bad,NULL),"UNKNOWN_SCHEMA_LEFT_NATIVE");
    NSMutableData *huge=[packed mutableCopy];fnfPutU32(huge,12,UINT32_MAX);check(!FnMacFestivalLandscapeConfiguration(huge,NULL),"DECOMPRESSION_LIMIT_ENFORCED");
    NSMutableData *trailing=[packed mutableCopy];[trailing appendData:[@"extra" dataUsingEncoding:NSUTF8StringEncoding]];check(!FnMacFestivalLandscapeConfiguration(trailing,NULL),"TRAILING_COMPRESSED_BYTES_REJECTED");
    check(FnMacInstallFestivalDefaults(),"NATIVE_HTTP_DELEGATE_ADAPTER_INSTALLED");
    FAppleHttpResponseDelegate *delegate=FAppleHttpResponseDelegate.new;FNFTestTask *download=task(200);
    [delegate URLSession:nil dataTask:download didReceiveData:[packed subdataWithRange:NSMakeRange(0,2)]];
    [delegate URLSession:nil dataTask:download didReceiveData:[packed subdataWithRange:NSMakeRange(2,packed.length-2)]];
    check([unpack(delegate.received)isEqual:landscape],"COMPLETE_ZLIB_STREAM_DELIVERED_WITHOUT_WAITING_FOR_TASK_COMPLETION");
    [delegate URLSession:nil task:download didCompleteWithError:nil];
    check([unpack(delegate.received)isEqual:landscape] && [delegate.events isEqual:@[@"data",@"complete"]],"DOWNLOADED_PROFILE_DEFAULTED_BEFORE_NATIVE_COMPLETION");
    check([[download.response allHeaderFields][@"Content-Length"]isEqual:@"123"],"TRANSPORT_RESPONSE_AND_HEADERS_UNCHANGED");
    delegate=FAppleHttpResponseDelegate.new;download=task(200);[delegate URLSession:nil dataTask:download didReceiveData:packed];[delegate URLSession:nil task:download didCompleteWithError:nil];
    check([delegate.received isEqual:packed],"LATER_USER_CHOICE_IN_SESSION_NOT_FORCED");
    atomic_store(&fnfStartupProfileHandled,NO);delegate=FAppleHttpResponseDelegate.new;download=task(200);NSError *cancel=[NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorCancelled userInfo:nil];
    [delegate URLSession:nil dataTask:download didReceiveData:[packed subdataWithRange:NSMakeRange(0,packed.length/2)]];[delegate URLSession:nil task:download didCompleteWithError:cancel];
    check([delegate.received isEqual:[packed subdataWithRange:NSMakeRange(0,packed.length/2)]] && delegate.seenError==cancel && !atomic_load(&fnfStartupProfileHandled),"CANCELLED_INCOMPLETE_DOWNLOAD_PRESERVES_BYTES_AND_ERROR");
    delegate=FAppleHttpResponseDelegate.new;download=task(500);[delegate URLSession:nil dataTask:download didReceiveData:packed];[delegate URLSession:nil task:download didCompleteWithError:nil];
    check([delegate.received isEqual:packed] && !atomic_load(&fnfStartupProfileHandled),"FAILED_HTTP_STATUS_UNMODIFIED");
    delegate=FAppleHttpResponseDelegate.new;download=task(200);NSData *ordinary=[@"unrelated body" dataUsingEncoding:NSUTF8StringEncoding];[delegate URLSession:nil dataTask:download didReceiveData:ordinary];
    check([delegate.received isEqual:ordinary],"UNRELATED_HTTP_DATA_FORWARDED_IMMEDIATELY");[delegate URLSession:nil task:download didCompleteWithError:nil];
    delegate=FAppleHttpResponseDelegate.new;download=task(200);NSData *invalid=[@"ECFD-invalid-profile" dataUsingEncoding:NSUTF8StringEncoding];[delegate URLSession:nil dataTask:download didReceiveData:invalid];[delegate URLSession:nil task:download didCompleteWithError:nil];
    check([delegate.received isEqual:invalid] && !atomic_load(&fnfStartupProfileHandled),"INVALID_PROFILE_DELIVERED_ORIGINAL_WITHOUT_ERROR_REWRITE");
    FAppleHttpResponseDelegate *parallel=FAppleHttpResponseDelegate.new;FNFTestTask *parallelTask=task(200);NSUInteger split=packed.length/2;
    [parallel URLSession:nil dataTask:parallelTask didReceiveData:[packed subdataWithRange:NSMakeRange(0,split)]];
    delegate=FAppleHttpResponseDelegate.new;download=task(200);[delegate URLSession:nil dataTask:download didReceiveData:packed];[delegate URLSession:nil task:download didCompleteWithError:nil];
    [parallel URLSession:nil dataTask:parallelTask didReceiveData:[packed subdataWithRange:NSMakeRange(split,packed.length-split)]];[parallel URLSession:nil task:parallelTask didCompleteWithError:nil];
    check([parallel.received isEqual:packed],"PARALLEL_BUFFERED_DOWNLOAD_RETAINS_ORIGINAL_BYTE_ORDER");
    atomic_store(&fnfStartupProfileHandled,NO);FAppleHttpResponseDelegate *one=FAppleHttpResponseDelegate.new,*two=FAppleHttpResponseDelegate.new,*three=FAppleHttpResponseDelegate.new;
    FNFTestTask *first=task(200),*secondTask=task(200),*third=task(200);NSData *prefix=[packed subdataWithRange:NSMakeRange(0,4)];
    [one URLSession:nil dataTask:first didReceiveData:prefix];[two URLSession:nil dataTask:secondTask didReceiveData:prefix];[three URLSession:nil dataTask:third didReceiveData:packed];
    check(atomic_load(&fnfBufferedDownloads)==2 && [three.received isEqual:packed],"MAXIMUM_TWO_PROFILE_BUFFERS_EXCESS_FORWARDED_NATIVE");
    [one URLSession:nil task:first didCompleteWithError:cancel];[two URLSession:nil task:secondTask didCompleteWithError:cancel];[three URLSession:nil task:third didCompleteWithError:cancel];
    check(atomic_load(&fnfBufferedDownloads)==0,"BUFFER_SLOTS_RELEASED_AFTER_COMPLETION");
    printf("FESTIVAL_DEFAULTS=%s\n",failed?"FAIL":"PASS");return failed;
}}
