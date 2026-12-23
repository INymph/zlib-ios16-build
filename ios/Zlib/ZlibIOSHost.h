#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Small Objective-C facade over the gomobile-generated Go bindings. Keeping
/// the bridge here isolates Swift from the generated C function signature.
@interface ZlibIOSHost : NSObject

+ (nullable NSString *)startDataDir:(NSString *)dataDir
                        downloadDir:(NSString *)downloadDir
                               port:(NSInteger)port
                              token:(NSString * _Nullable * _Nullable)outToken
                              error:(NSString * _Nullable * _Nullable)outError
    NS_SWIFT_NAME(start(dataDir:downloadDir:port:token:error:));

+ (void)stop;

@end

NS_ASSUME_NONNULL_END
