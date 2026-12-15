#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

BOOL DisbarNativeVisibilityIsAvailable(void);

void DisbarNativeVisibilityActivate(NSArray<NSNumber *> *allowedSystemItems,
                                    NSArray<NSString *> *allowedBundleIdentifiers,
                                    void (^completion)(id _Nullable assertion, NSError * _Nullable error));

void DisbarNativeVisibilityInvalidate(id _Nullable assertion);

NS_ASSUME_NONNULL_END
