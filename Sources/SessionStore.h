#import <Foundation/Foundation.h>
// Used only by the native bootstrap, never linked into the injected adapter.
void FnMacSessionStorePrepare(void);
unsigned long long FnMacSessionStoreReadCount(void);
NSData * _Nonnull FnMacSessionStoreRequest(NSData * _Nonnull request);

#import "SessionDiscovery.h"
