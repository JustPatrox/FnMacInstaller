#import <Foundation/Foundation.h>
#include <zlib.h>
@interface FNFHTTPTask:NSObject
@property NSHTTPURLResponse *response;
@end
@implementation FNFHTTPTask
@end
@interface FAppleHttpResponseDelegate:NSObject
@property NSMutableData *body;
-(void)URLSession:(id)session dataTask:(id)task didReceiveData:(NSData *)data;
-(void)URLSession:(id)session task:(id)task didCompleteWithError:(NSError *)error;
@end
@implementation FAppleHttpResponseDelegate
-(instancetype)init{if((self=[super init]))_body=NSMutableData.data;return self;}
-(void)URLSession:(id)session dataTask:(id)task didReceiveData:(NSData *)data{[self.body appendData:data];}
-(void)URLSession:(id)session task:(id)task didCompleteWithError:(NSError *)error{}
@end
int main(int argc,const char **argv){@autoreleasepool{
    if(argc!=2)return 64;NSData *source=[NSData dataWithContentsOfFile:@(argv[1])];if(source.length<16)return 66;
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    FAppleHttpResponseDelegate *delegate=FAppleHttpResponseDelegate.new;FNFHTTPTask *task=FNFHTTPTask.new;
    task.response=[[NSHTTPURLResponse alloc]initWithURL:[NSURL URLWithString:@"https://example.invalid/profile"]statusCode:200 HTTPVersion:@"HTTP/1.1" headerFields:@{}];
    [delegate URLSession:nil dataTask:task didReceiveData:[source subdataWithRange:NSMakeRange(0,2)]];
    [delegate URLSession:nil dataTask:task didReceiveData:[source subdataWithRange:NSMakeRange(2,source.length-2)]];
    [delegate URLSession:nil task:task didCompleteWithError:nil];
    NSData *body=delegate.body;uint32_t nativeSize=0;if(body.length<16)return 1;memcpy(&nativeSize,(const char *)body.bytes+12,4);nativeSize=CFSwapInt32LittleToHost(nativeSize);
    if(!nativeSize || nativeSize>4*1024*1024)return 1;NSMutableData *native=[NSMutableData dataWithLength:nativeSize];uLongf length=nativeSize;
    if(uncompress(native.mutableBytes,&length,(const Bytef *)body.bytes+16,body.length-16)!=Z_OK)return 1;
    NSData *landscape=[@"EMobileGameplayOrientationMode::Landscape"dataUsingEncoding:NSUTF8StringEncoding];
    BOOL found=[native rangeOfData:landscape options:0 range:NSMakeRange(0,native.length)].location!=NSNotFound;
    printf("FESTIVAL_STARTUP_HTTP=%s\n",found?"LANDSCAPE":"PORTRAIT");return found?0:1;
}}
