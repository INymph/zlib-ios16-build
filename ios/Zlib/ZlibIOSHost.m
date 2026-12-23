#import "ZlibIOSHost.h"
#import <Zlibmobile/Zlibmobile.objc.h>

@implementation ZlibIOSHost

+ (NSString *)startDataDir:(NSString *)dataDir
               downloadDir:(NSString *)downloadDir
                      port:(NSInteger)port
                     token:(NSString * _Nullable * _Nullable)outToken
                     error:(NSString * _Nullable * _Nullable)outError {
  NSError *err = nil;
  NSString *address = ZlibmobileStart(dataDir, downloadDir, (long)port, &err);
  if (err != nil || address == nil) {
    if (outError != NULL) {
      *outError = err.localizedDescription ?: @"zlib failed to start";
    }
    return nil;
  }
  if (outToken != NULL) {
    *outToken = ZlibmobileSetupToken();
  }
  return address;
}

+ (void)stop {
  ZlibmobileStop();
}

@end
