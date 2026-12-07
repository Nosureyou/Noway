#import "KeyboardPasteConfig.h"
#import "KeyboardPastePreferences.h"
#import "KeyboardPasteBridge.h"

@interface KeyboardPasteConfig ()
@property (atomic, copy) NSDictionary *snapshot;
@property (nonatomic, strong) dispatch_queue_t reloadQueue;
@end

static void keyboard_paste_preferencesDidChange(CFNotificationCenterRef center, void *observer,
                                                CFStringRef name, const void *object, CFDictionaryRef info) {
    KeyboardPasteConfig *config = (__bridge KeyboardPasteConfig *)observer;
    dispatch_async(config.reloadQueue, ^{
        [config keyboard_paste_reload];
    });
}

@implementation KeyboardPasteConfig

+ (instancetype)keyboard_paste_shared {
    static KeyboardPasteConfig *instance;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        instance = [[self alloc] init];
    });
    return instance;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _reloadQueue = dispatch_queue_create("com.keyboardpaste.preferences", DISPATCH_QUEUE_SERIAL);
        [self keyboard_paste_reload];
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
            (__bridge const void *)self, keyboard_paste_preferencesDidChange,
            (__bridge CFStringRef)KeyboardPastePreferencesChangedNotification, NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately);
        // Close the window between the first read and observer registration.
        dispatch_async(_reloadQueue, ^{ [self keyboard_paste_reload]; });
    }
    return self;
}

- (void)keyboard_paste_reload {
    self.snapshot = keyboard_paste_readPreferences();
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:KeyboardPastePreferencesChangedNotification object:self];
    });
}

- (id)keyboard_paste_valueForKey:(NSString *)key defaultValue:(id)defaultValue {
    return self.snapshot[key] ?: defaultValue;
}

- (BOOL)keyboard_paste_isEnabled {
    id value = [self keyboard_paste_valueForKey:@"enabled" defaultValue:@(NO)];
    return [value isKindOfClass:[NSNumber class]] ? [value boolValue] : NO;
}

- (void)dealloc {
    CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                            (__bridge const void *)self);
}

@end
