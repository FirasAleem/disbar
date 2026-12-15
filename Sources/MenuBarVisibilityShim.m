#import "MenuBarVisibilityShim.h"
#import <dlfcn.h>
#import <objc/message.h>

static NSString *const kFrameworkPath = @"/System/Library/PrivateFrameworks/MenuBarClientCore.framework/MenuBarClientCore";
static NSString *const kConfigClassName = @"MBAssessmentModeConfiguration";
static NSString *const kAssertionClassName = @"MBAssessmentModeAssertion";

static NSError *DisbarVisibilityError(NSString *reason) {
    return [NSError errorWithDomain:@"com.stuible.Disbar.NativeVisibility"
                               code:1
                           userInfo:@{NSLocalizedDescriptionKey: reason}];
}

BOOL DisbarNativeVisibilityIsAvailable(void) {
    static dispatch_once_t onceToken;
    static BOOL loaded = NO;
    dispatch_once(&onceToken, ^{
        loaded = dlopen(kFrameworkPath.fileSystemRepresentation, RTLD_NOW | RTLD_LOCAL) != NULL;
    });
    if (!loaded) {
        return NO;
    }
    Class configClass = NSClassFromString(kConfigClassName);
    Class assertionClass = NSClassFromString(kAssertionClassName);
    return configClass && assertionClass
        && [configClass instancesRespondToSelector:@selector(initWithAllowedSystemItems:allowedBundleIdentifiers:)]
        && [assertionClass instancesRespondToSelector:@selector(activateWithConfiguration:completionHandler:)]
        && [assertionClass instancesRespondToSelector:@selector(invalidate)];
}

void DisbarNativeVisibilityActivate(NSArray<NSNumber *> *allowedSystemItems,
                                    NSArray<NSString *> *allowedBundleIdentifiers,
                                    void (^completion)(id _Nullable assertion, NSError * _Nullable error)) {
    void (^finish)(id, NSError *) = ^(id assertion, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            completion(assertion, error);
        });
    };

    if (!DisbarNativeVisibilityIsAvailable()) {
        finish(nil, DisbarVisibilityError(@"MenuBarClientCore is unavailable on this macOS version."));
        return;
    }

    @try {
        id config = ((id (*)(id, SEL, NSArray *, NSArray *))objc_msgSend)(
            [NSClassFromString(kConfigClassName) alloc],
            @selector(initWithAllowedSystemItems:allowedBundleIdentifiers:),
            [allowedSystemItems copy],
            [allowedBundleIdentifiers copy]
        );
        id assertion = [[NSClassFromString(kAssertionClassName) alloc] init];
        if (!config || !assertion) {
            finish(nil, DisbarVisibilityError(@"Failed to allocate MenuBarClientCore objects."));
            return;
        }
        ((void (*)(id, SEL, id, void (^)(NSError *)))objc_msgSend)(
            assertion,
            @selector(activateWithConfiguration:completionHandler:),
            config,
            ^(NSError *error) {
                finish(error ? nil : assertion, error);
            }
        );
    } @catch (NSException *exception) {
        finish(nil, DisbarVisibilityError([NSString stringWithFormat:@"%@: %@", exception.name, exception.reason]));
    }
}

void DisbarNativeVisibilityInvalidate(id _Nullable assertion) {
    if (!assertion) return;
    @try {
        if ([assertion respondsToSelector:@selector(invalidate)]) {
            ((void (*)(id, SEL))objc_msgSend)(assertion, @selector(invalidate));
        }
    } @catch (NSException *exception) {
        NSLog(@"Disbar: invalidate raised %@: %@", exception.name, exception.reason);
    }
}
