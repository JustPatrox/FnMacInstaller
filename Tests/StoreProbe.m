// Mock StoreKit classes: no Apple login, network request or purchase is performed.
#import <Foundation/Foundation.h>
#ifdef FNMAC_SPOOFED_BUNDLE_ID
// Simulate the supplied tweak changing the runtime getter, not the real plist.
@implementation NSBundle (FnMacSpoofedIdentityFixture)
- (NSString *)bundleIdentifier { return @"com.epicgames.fortnite"; }
@end
#endif
static int receiptStarts,productStarts,productCancels;
@interface SKRequest:NSObject
@property(nonatomic,weak) id delegate;
- (void)start; - (void)cancel;
@end
@interface SKReceiptRefreshRequest:SKRequest @end
@interface SKProductsRequest:SKRequest @end
@interface SKPaymentQueue:NSObject
+ (BOOL)canMakePayments;
@end
@implementation SKRequest
- (void)start {
    if ([self isKindOfClass:SKReceiptRefreshRequest.class]) receiptStarts++; else productStarts++;
}
- (void)cancel { if (![self isKindOfClass:SKReceiptRefreshRequest.class])productCancels++; }
@end
@implementation SKReceiptRefreshRequest @end
@implementation SKProductsRequest @end
@implementation SKPaymentQueue
+ (BOOL)canMakePayments {return YES;}
@end
@interface ProbeDelegate:NSObject
@property int failures,successes;
@property(nonatomic,strong) NSError *error;
@end
@implementation ProbeDelegate
- (void)request:(SKRequest *)request didFailWithError:(NSError *)error {self.failures++;self.error=error;}
- (void)requestDidFinish:(SKRequest *)request {self.successes++;}
@end
int main(int argc,char **argv) { @autoreleasepool {
    BOOL baseline=argc==2 && !strcmp(argv[1],"baseline");
    ProbeDelegate *delegate=[ProbeDelegate new],*cancelled=[ProbeDelegate new];
    SKReceiptRefreshRequest *receipt=[SKReceiptRefreshRequest new];receipt.delegate=delegate;
    SKReceiptRefreshRequest *cancel=[SKReceiptRefreshRequest new];cancel.delegate=cancelled;
    SKProductsRequest *products=[SKProductsRequest new];
    [receipt start];[receipt start];[cancel start];[cancel cancel];[products start];[products cancel];
    NSDate *until=[NSDate dateWithTimeIntervalSinceNow:.1];
    while ([until timeIntervalSinceNow]>0) [[NSRunLoop currentRunLoop] runUntilDate:until];
    if (baseline) {printf("BASELINE_RECEIPT_STARTS=%d\n",receiptStarts);return receiptStarts>0?0:1;}
    BOOL ok=receiptStarts==0 && !SKPaymentQueue.canMakePayments && delegate.failures==1 && delegate.successes==0 &&
        [delegate.error.domain isEqual:@"SKErrorDomain"] && delegate.error.code==4 && cancelled.failures==0 &&
        productStarts==1 && productCancels==1;
    printf("RECEIPT_NATIVE_STARTS=%d\nRECEIPT_FAILURES=%d CODE=%ld\nRECEIPT_SUCCESS_CALLBACKS=%d\nPRODUCT_REQUEST_UNCHANGED=%d\nCANCELLED_REQUEST_CALLBACKS=%d\nSTORE_STARTUP_ADAPTER=%s\n",
        receiptStarts,delegate.failures,(long)delegate.error.code,delegate.successes,productStarts==1 && productCancels==1,cancelled.failures,ok?"PASS":"FAIL");
    return ok?0:1;
}}
