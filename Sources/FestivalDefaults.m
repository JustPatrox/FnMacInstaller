#import "FestivalDefaults.h"
#include <zlib.h>
#import <objc/runtime.h>
#include <stdatomic.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <unistd.h>
#include <string.h>

static atomic_uint fnfReports;
static void fnfReport(NSString *message) {
    if(atomic_fetch_add_explicit(&fnfReports,1,memory_order_relaxed)>=32)return;
    NSLog(@"FNFESTIVAL %@",message);
    NSString *home=NSHomeDirectory();BOOL directory=NO;
    if(![NSFileManager.defaultManager fileExistsAtPath:[home stringByAppendingPathComponent:@"Documents/FortniteGame/Saved"]isDirectory:&directory] || !directory)return;
    NSString *path=[home stringByAppendingPathComponent:@"Documents/FnMacFestivalDefaults.log"];
    int fd=open(path.fileSystemRepresentation,O_WRONLY|O_CREAT|O_APPEND|O_NOFOLLOW|O_CLOEXEC|O_NONBLOCK,0600);if(fd<0)return;
    struct stat info;NSData *line=[[message stringByAppendingString:@"\n"]dataUsingEncoding:NSUTF8StringEncoding];
    if(fstat(fd,&info)==0 && S_ISREG(info.st_mode) && info.st_uid==geteuid() && info.st_size>=0 && info.st_size+line.length<=16384)write(fd,line.bytes,line.length);
    close(fd);
}

static const NSUInteger FNFMaximum=4*1024*1024;
static void fnfRequire(BOOL valid) {
    if(!valid)@throw [NSException exceptionWithName:@"FnMacFestivalFormat" reason:nil userInfo:nil];
}
static uint32_t fnfU32(NSData *data,NSUInteger *offset) {
    fnfRequire(*offset<=data.length && data.length-*offset>=4);
    uint32_t value;memcpy(&value,(const char *)data.bytes+*offset,4);*offset+=4;return CFSwapInt32LittleToHost(value);
}
static uint8_t fnfByte(NSData *data,NSUInteger *offset) {
    fnfRequire(*offset<data.length);return ((const uint8_t *)data.bytes)[(*offset)++];
}
static void fnfPutU32(NSMutableData *data,NSUInteger offset,uint32_t value) {
    fnfRequire(offset<=data.length && data.length-offset>=4);value=CFSwapInt32HostToLittle(value);
    [data replaceBytesInRange:NSMakeRange(offset,4) withBytes:&value];
}
static void fnfAppendU32(NSMutableData *data,uint32_t value) {
    value=CFSwapInt32HostToLittle(value);[data appendBytes:&value length:4];
}
static NSString *fnfString(NSData *data,NSUInteger *offset) {
    uint32_t length=fnfU32(data,offset);fnfRequire(length>0 && length<=1024 && *offset<=data.length && length<=data.length-*offset);
    const char *bytes=(const char *)data.bytes+*offset;
    fnfRequire(bytes[length-1]==0 && !memchr(bytes,0,length-1));
    NSString *value=[[NSString alloc]initWithBytes:bytes length:length-1 encoding:NSUTF8StringEncoding];fnfRequire(value!=nil);
    *offset+=length;return value;
}
static NSData *fnfEncodedString(NSString *value) {
    NSData *bytes=[value dataUsingEncoding:NSUTF8StringEncoding];NSMutableData *result=NSMutableData.data;
    fnfAppendU32(result,(uint32_t)bytes.length+1);[result appendData:bytes];uint8_t zero=0;[result appendBytes:&zero length:1];return result;
}
static NSArray *fnfType(NSData *data,NSUInteger *offset,NSUInteger depth) {
    fnfRequire(depth<=8);NSString *name=fnfString(data,offset);uint32_t count=fnfU32(data,offset);fnfRequire(count<=8);
    NSMutableArray *children=NSMutableArray.new;for(uint32_t i=0;i<count;i++)[children addObject:fnfType(data,offset,depth+1)];return @[name,children];
}
static NSArray *fnfLeaf(NSString *name){return @[name,@[]];}
static void fnfWriteType(NSMutableData *data,NSArray *type) {
    [data appendData:fnfEncodedString(type[0])];NSArray *children=type[1];fnfAppendU32(data,(uint32_t)children.count);
    for(NSArray *child in children)fnfWriteType(data,child);
}
@interface FNFTag:NSObject
@property NSString *name;
@property NSArray *type;
@property NSRange range,dataRange;
@property NSUInteger sizeOffset;
@property uint8_t flags;
@end
@implementation FNFTag
@end
static FNFTag *fnfTag(NSData *data,NSUInteger *offset,NSUInteger end) {
    fnfRequire(end<=data.length && *offset<end);NSUInteger start=*offset;FNFTag *tag=FNFTag.new;tag.name=fnfString(data,offset);
    if([tag.name isEqualToString:@"None"]){tag.range=NSMakeRange(start,*offset-start);fnfRequire(*offset<=end);return tag;}
    tag.type=fnfType(data,offset,0);tag.sizeOffset=*offset;uint32_t size=fnfU32(data,offset);tag.flags=fnfByte(data,offset);
    fnfRequire(!(tag.flags&~0x11));if(tag.flags&1)fnfU32(data,offset);
    fnfRequire(*offset<=end && size<=end-*offset);tag.dataRange=NSMakeRange(*offset,size);*offset+=size;tag.range=NSMakeRange(start,*offset-start);return tag;
}
static NSUInteger fnfBody(NSData *data) {
    NSUInteger offset=0;fnfRequire(fnfU32(data,&offset)==0xa2189de9);fnfU32(data,&offset);
    uint32_t version=fnfU32(data,&offset);fnfRequire(version>=1012 && version<=1100);offset=22;
    fnfRequire([fnfString(data,&offset) hasPrefix:@"++Fortnite+Release-"]);fnfU32(data,&offset);
    fnfRequire(fnfByte(data,&offset)==1 && fnfByte(data,&offset)==3);uint32_t versions=fnfU32(data,&offset);
    fnfRequire(versions<=512 && offset<=data.length && versions*20<=data.length-offset);offset+=versions*20;
    fnfRequire(fnfByte(data,&offset)==0);return offset;
}
static NSData *fnfTagData(NSData *source,FNFTag *tag,NSData *value) {
    fnfRequire(value.length<=FNFMaximum);NSMutableData *result=[[source subdataWithRange:NSMakeRange(tag.range.location,tag.dataRange.location-tag.range.location)]mutableCopy];
    fnfPutU32(result,tag.sizeOffset-tag.range.location,(uint32_t)value.length);[result appendData:value];return result;
}
static NSData *fnfNewTag(NSString *name,NSArray *type,NSData *value) {
    NSMutableData *result=NSMutableData.data;[result appendData:fnfEncodedString(name)];fnfWriteType(result,type);fnfAppendU32(result,(uint32_t)value.length);
    uint8_t zero=0;[result appendBytes:&zero length:1];[result appendData:value];return result;
}
static NSArray *fnfOrientationType(void) {
    return @[@"EnumProperty",@[@[@"EMobileGameplayOrientationMode",@[fnfLeaf(@"/Script/PilgrimSettingsRuntime")]],fnfLeaf(@"ByteProperty")]];
}
static NSData *fnfLandscapeTag(void) {
    return fnfNewTag(@"MobileGameplayOrientationMode",fnfOrientationType(),fnfEncodedString(@"EMobileGameplayOrientationMode::Landscape"));
}
static NSData *fnfPilgrim(NSData *source) {
    NSUInteger offset=fnfBody(source),end=NSNotFound;FNFTag *orientation=nil;
    for(NSUInteger i=0;i<256;i++) {
        FNFTag *tag=fnfTag(source,&offset,source.length);
        if([tag.name isEqualToString:@"None"]){end=tag.range.location;break;}
        if(![tag.name isEqualToString:@"MobileGameplayOrientationMode"])continue;
        fnfRequire(!orientation && tag.flags==0 && [tag.type isEqual:fnfOrientationType()]);orientation=tag;
        NSUInteger valueOffset=tag.dataRange.location;NSString *value=fnfString(source,&valueOffset);
        fnfRequire(valueOffset==NSMaxRange(tag.dataRange) && [@[@"EMobileGameplayOrientationMode::Portrait",@"EMobileGameplayOrientationMode::Landscape"]containsObject:value]);
    }
    fnfRequire(end!=NSNotFound);
    NSMutableData *result=[source mutableCopy];NSRange replace=orientation?orientation.range:NSMakeRange(end,0);
    NSData *landscape=fnfLandscapeTag();[result replaceBytesInRange:replace withBytes:landscape.bytes length:landscape.length];return result;
}
static NSData *fnfArchive(NSData *source) {
    NSUInteger offset=fnfBody(source);FNFTag *schemas=fnfTag(source,&offset,source.length);
    NSArray *schemaType=@[@"ArrayProperty",@[@[@"StructProperty",@[@[@"FortClientSettingRecordPartitionSchema",@[fnfLeaf(@"/Script/FortniteGame")]]]]]];
    fnfRequire([schemas.name isEqualToString:@"SettingRecordPartitionSchemas"] && schemas.flags==0 && [schemas.type isEqual:schemaType]);
    offset=schemas.dataRange.location;uint32_t count=fnfU32(source,&offset);fnfRequire(count<=64);
    NSMutableData *array=NSMutableData.data;fnfAppendU32(array,count);BOOL found=NO;
    NSArray *byteArray=@[@"ArrayProperty",@[fnfLeaf(@"ByteProperty")]];
    for(uint32_t i=0;i<count;i++) {
        NSUInteger start=offset;FNFTag *name=nil,*contents=nil,*version=nil;BOOL terminated=NO;
        for(NSUInteger n=0;n<32;n++) {
            FNFTag *tag=fnfTag(source,&offset,NSMaxRange(schemas.dataRange));
            if([tag.name isEqualToString:@"None"]){terminated=YES;break;}
            if([tag.name isEqualToString:@"ResolvingPartitionName"]){fnfRequire(!name);name=tag;}
            if([tag.name isEqualToString:@"PartitionContents"]){fnfRequire(!contents);contents=tag;}
            if([tag.name isEqualToString:@"PartitionVersion"]){fnfRequire(!version);version=tag;}
        }
        fnfRequire(terminated && name && contents && version && name.flags==0 && [name.type isEqual:fnfLeaf(@"NameProperty")]);
        NSUInteger nameOffset=name.dataRange.location;NSString *partition=fnfString(source,&nameOffset);fnfRequire(nameOffset==NSMaxRange(name.dataRange));
        if(![partition isEqualToString:@"PilgrimPartition"]){[array appendData:[source subdataWithRange:NSMakeRange(start,offset-start)]];continue;}
        fnfRequire(!found && version.flags==0 && [version.type isEqual:fnfLeaf(@"IntProperty")] && version.dataRange.length==4);
        NSUInteger versionOffset=version.dataRange.location;fnfRequire(fnfU32(source,&versionOffset)==0);found=YES;
        fnfRequire(contents.flags==0 && [contents.type isEqual:byteArray]);NSUInteger contentOffset=contents.dataRange.location;
        uint32_t length=fnfU32(source,&contentOffset);fnfRequire(length==NSMaxRange(contents.dataRange)-contentOffset);
        NSData *updated=fnfPilgrim([source subdataWithRange:NSMakeRange(contentOffset,length)]);NSMutableData *payload=NSMutableData.data;
        fnfAppendU32(payload,(uint32_t)updated.length);[payload appendData:updated];
        [array appendData:[source subdataWithRange:NSMakeRange(start,contents.range.location-start)]];[array appendData:fnfTagData(source,contents,payload)];
        [array appendData:[source subdataWithRange:NSMakeRange(NSMaxRange(contents.range),offset-NSMaxRange(contents.range))]];
    }
    fnfRequire(offset==NSMaxRange(schemas.dataRange));
    if(!found) {
        fnfRequire(count<64);
        NSMutableData *inner=[[source subdataWithRange:NSMakeRange(0,fnfBody(source))]mutableCopy];[inner appendData:fnfLandscapeTag()];[inner appendData:fnfEncodedString(@"None")];
        fnfAppendU32(inner,0);
        NSMutableData *payload=NSMutableData.data;fnfAppendU32(payload,(uint32_t)inner.length);[payload appendData:inner];
        NSMutableData *version=NSMutableData.data;fnfAppendU32(version,0);
        [array appendData:fnfNewTag(@"PartitionVersion",fnfLeaf(@"IntProperty"),version)];
        [array appendData:fnfNewTag(@"ResolvingPartitionName",fnfLeaf(@"NameProperty"),fnfEncodedString(@"PilgrimPartition"))];
        [array appendData:fnfNewTag(@"PartitionContents",byteArray,payload)];[array appendData:fnfEncodedString(@"None")];fnfPutU32(array,0,count+1);
    }
    NSMutableData *result=[source mutableCopy];NSData *updated=fnfTagData(source,schemas,array);
    [result replaceBytesInRange:schemas.range withBytes:updated.bytes length:updated.length];fnfRequire(result.length<=FNFMaximum);return result;
}
NSData *FnMacFestivalLandscapeConfiguration(NSData *source,BOOL *changed) {
    if(changed)*changed=NO;
    @try {
        fnfRequire(source.length>=16 && source.length<=FNFMaximum);BOOL compressed=!memcmp(source.bytes,"ECFD",4);NSData *native=source;
        if(compressed) {
            NSUInteger offset=8;fnfRequire(fnfU32(source,&offset)==1);uint32_t size=fnfU32(source,&offset);fnfRequire(size>0 && size<=FNFMaximum);
            NSMutableData *buffer=[NSMutableData dataWithLength:size];uLongf length=size;uLong consumed=source.length-16;
            fnfRequire(uncompress2(buffer.mutableBytes,&length,(const Bytef *)source.bytes+16,&consumed)==Z_OK && length==size && consumed==source.length-16);native=buffer;
        }
        NSData *updated=fnfArchive(native);if([updated isEqual:native])return source;
        if(changed)*changed=YES;if(!compressed)return updated;
        NSMutableData *result=[[source subdataWithRange:NSMakeRange(0,16)]mutableCopy];fnfPutU32(result,12,(uint32_t)updated.length);
        uLongf bound=compressBound(updated.length);NSMutableData *payload=[NSMutableData dataWithLength:bound];
        fnfRequire(compress2(payload.mutableBytes,&bound,updated.bytes,updated.length,Z_DEFAULT_COMPRESSION)==Z_OK);payload.length=bound;[result appendData:payload];return result;
    } @catch(NSException *exception) {if(changed)*changed=NO;return nil;}
}
static char FNFTaskStateKey;
static atomic_bool fnfStartupProfileHandled;
static atomic_uint fnfBufferedDownloads;
@interface FNFDownload:NSObject
@property NSMutableData *bytes;
@end
@implementation FNFDownload
@end
static NSData *fnfDefaultProfile(NSData *bytes,id task) {
    if(atomic_load_explicit(&fnfStartupProfileHandled,memory_order_relaxed))return nil;
    id response=[task respondsToSelector:@selector(response)]?[task response]:nil;
    NSInteger status=[response respondsToSelector:@selector(statusCode)]?[response statusCode]:0;
    if(status!=200 && status!=206)return nil;
    BOOL changed=NO;NSData *updated=FnMacFestivalLandscapeConfiguration(bytes,&changed);
    if(!updated)return nil;
    BOOL expected=NO;
    if(!atomic_compare_exchange_strong_explicit(&fnfStartupProfileHandled,&expected,YES,memory_order_relaxed,memory_order_relaxed))return nil;
    fnfReport(changed?@"STARTUP_LANDSCAPE=APPLIED":@"STARTUP_LANDSCAPE=ALREADY_SET");return updated;
}
static void fnfReceive(id delegate,SEL selector,id session,id task,NSData *data,IMP original) {
    if(atomic_load_explicit(&fnfStartupProfileHandled,memory_order_relaxed) && ![objc_getAssociatedObject(task,&FNFTaskStateKey)isKindOfClass:FNFDownload.class]) {
        ((void(*)(id,SEL,id,id,id))original)(delegate,selector,session,task,data);return;
    }
    BOOL forward=YES;NSData *delivered=nil;
    @synchronized(task) {
        id state=objc_getAssociatedObject(task,&FNFTaskStateKey);
        if(!state) {
            if(!atomic_load_explicit(&fnfStartupProfileHandled,memory_order_relaxed) && data.length<=FNFMaximum && (data.length<4 || !memcmp(data.bytes,"ECFD",4))) {
                unsigned int count=atomic_load_explicit(&fnfBufferedDownloads,memory_order_relaxed);
                while(count<2 && !atomic_compare_exchange_weak_explicit(&fnfBufferedDownloads,&count,count+1,memory_order_relaxed,memory_order_relaxed)){}
                if(count<2){FNFDownload *download=FNFDownload.new;download.bytes=NSMutableData.data;state=download;fnfReport(@"PROFILE_CANDIDATE_BUFFERED");}else state=@NO;
            } else state=@NO;
            objc_setAssociatedObject(task,&FNFTaskStateKey,state,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        if([state isKindOfClass:FNFDownload.class]) {
            FNFDownload *download=state;
            if(data.length<=FNFMaximum-download.bytes.length){
                [download.bytes appendData:data];forward=NO;
                BOOL mismatch=download.bytes.length>=4 && memcmp(download.bytes.bytes,"ECFD",4);
                if(!mismatch)delivered=fnfDefaultProfile(download.bytes,task);
                if(mismatch || delivered) {
                    if(!delivered)delivered=[download.bytes copy];
                    objc_setAssociatedObject(task,&FNFTaskStateKey,@NO,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                    atomic_fetch_sub_explicit(&fnfBufferedDownloads,1,memory_order_relaxed);
                }
            }
            else {delivered=[download.bytes copy];objc_setAssociatedObject(task,&FNFTaskStateKey,@NO,OBJC_ASSOCIATION_RETAIN_NONATOMIC);atomic_fetch_sub_explicit(&fnfBufferedDownloads,1,memory_order_relaxed);}
        }
    }
    if(delivered.length)((void(*)(id,SEL,id,id,id))original)(delegate,selector,session,task,delivered);
    if(forward)((void(*)(id,SEL,id,id,id))original)(delegate,selector,session,task,data);
}
static void fnfComplete(id delegate,SEL selector,id session,id task,NSError *error,IMP originalData,IMP originalComplete) {
    NSData *bytes=nil;
    @synchronized(task) {
        id state=objc_getAssociatedObject(task,&FNFTaskStateKey);
        if([state isKindOfClass:FNFDownload.class]){bytes=[((FNFDownload *)state).bytes copy];atomic_fetch_sub_explicit(&fnfBufferedDownloads,1,memory_order_relaxed);}
        objc_setAssociatedObject(task,&FNFTaskStateKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    if(bytes) {
        NSData *delivered=bytes;
        id response=[task respondsToSelector:@selector(response)]?[task response]:nil;
        NSInteger status=[response respondsToSelector:@selector(statusCode)]?[response statusCode]:0;
        fnfReport([NSString stringWithFormat:@"PROFILE_COMPLETE bytes=%lu http=%ld error=%ld",(unsigned long)bytes.length,(long)status,(long)(error?error.code:0)]);
        if(!error){NSData *updated=fnfDefaultProfile(bytes,task);if(updated)delivered=updated;}
        if(delivered.length)((void(*)(id,SEL,id,id,id))originalData)(delegate,sel_registerName("URLSession:dataTask:didReceiveData:"),session,task,delivered);
    }
    ((void(*)(id,SEL,id,id,id))originalComplete)(delegate,selector,session,task,error);
}
BOOL FnMacInstallFestivalDefaults(void) {
    static NSMutableSet<NSString *> *installed;if(!installed)installed=NSMutableSet.new;
    if(!NSThread.isMainThread)return NO;
    for(NSString *name in @[@"FAppleHttpResponseDelegate",@"FApplePlatformHttpBackgroundSessionDelegate"]) {
    if([installed containsObject:name])continue;Class cls=NSClassFromString(name);
    SEL data=sel_registerName("URLSession:dataTask:didReceiveData:"),complete=sel_registerName("URLSession:task:didCompleteWithError:");
    Method dataMethod=class_getInstanceMethod(cls,data),completeMethod=class_getInstanceMethod(cls,complete);
    BOOL valid=YES;
    for(NSUInteger i=0;i<2;i++) {
        Method method=i?completeMethod:dataMethod;if(!method || method_getNumberOfArguments(method)!=5){valid=NO;break;}
        char type[16]={0};method_getReturnType(method,type,sizeof(type));if(type[0]!='v'){valid=NO;break;}
        for(unsigned int argument=2;argument<5;argument++){method_getArgumentType(method,argument,type,sizeof(type));if(type[0]!='@'){valid=NO;break;}}
    }
    if(!valid)continue;
    IMP oldData=method_getImplementation(dataMethod),oldComplete=method_getImplementation(completeMethod);
    IMP receive=imp_implementationWithBlock(^(id object,id session,id task,NSData *bytes){fnfReceive(object,data,session,task,bytes,oldData);});
    IMP finish=imp_implementationWithBlock(^(id object,id session,id task,NSError *error){fnfComplete(object,complete,session,task,error,oldData,oldComplete);});
    if(!class_addMethod(cls,data,receive,method_getTypeEncoding(dataMethod)))method_setImplementation(dataMethod,receive);
    if(!class_addMethod(cls,complete,finish,method_getTypeEncoding(completeMethod)))method_setImplementation(completeMethod,finish);
    [installed addObject:name];fnfReport([@"ADAPTER_INSTALLED="stringByAppendingString:name]);
    }
    return installed.count>0;
}
static void fnfInstallAttempt(NSUInteger attempt) {
    if(FnMacInstallFestivalDefaults() || attempt>=40)return;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,250*NSEC_PER_MSEC),dispatch_get_main_queue(),^{fnfInstallAttempt(attempt+1);});
}
__attribute__((constructor)) static void fnfLoad(void) {
    dispatch_async(dispatch_get_main_queue(),^{fnfInstallAttempt(0);});
}
