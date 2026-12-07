#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "KeyboardPasteConfig.h"
#import "KeyboardPastePrivate.h"
#import "KeyboardPasteButton.h"
#import "KeyboardPasteBridge.h"

// SpringBoard half. SBKeyboard is SpringBoard's window for the connected keyboard; its
// `owner` is the foreground app's first responder, which is where insertText: lands.

static SBKeyboard *keyboard_paste_liveKeyboardWindow(void) {
    for (UIWindowScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        for (UIWindow *window in scene.windows) {
            if ([window isKindOfClass:[SBKeyboard class]]) return (SBKeyboard *)window;
        }
    }
    return nil;
}

static void keyboard_paste_handleInsertNotification(CFNotificationCenterRef center, void *observer,
                                                       CFStringRef name, const void *object, CFDictionaryRef info) {
    NSDictionary *payload = keyboard_paste_insertPayloadFromBase64((__bridge NSString *)object);
    if (!payload) return;
    NSString *text = payload[@"text"];
    NSString *token = payload[@"token"];
    if (![text isKindOfClass:[NSString class]] || text.length == 0) return;
    if (![token isKindOfClass:[NSString class]]) return;

    dispatch_async(dispatch_get_main_queue(), ^{
        if (![[KeyboardPasteConfig keyboard_paste_shared] keyboard_paste_isEnabled]) return;
        SBKeyboard *keyboardWindow = keyboard_paste_liveKeyboardWindow();
        Ivar tokenIvar = keyboardWindow ? class_getInstanceVariable([SBKeyboard class], KEYBOARDPASTE_TOKEN_KEY) : NULL;
        if (!keyboardWindow || !tokenIvar) return;

        // A resent notification for the same request must not paste twice.
        NSString *handled = object_getIvar(keyboardWindow, tokenIvar);
        if ([handled isEqualToString:token]) return;
        object_setIvar(keyboardWindow, tokenIvar, token);

        UIResponder *responder = keyboardWindow.owner;
        SEL insertSelector = NSSelectorFromString(@"insertText:");
        if (![responder isKindOfClass:[UIResponder class]]) return;
        if (!responder.isFirstResponder) return;
        if (![responder respondsToSelector:insertSelector]) return;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
        [responder performSelector:insertSelector withObject:text];
#pragma clang diagnostic pop
    });
}

static void keyboard_paste_handleButtonTap(SBKeyboard *self, SEL _cmd, UIButton *sender) {
    // The keyboard process cannot read UIPasteboard without the iOS 16 paste prompt, so
    // SpringBoard reads it once, here, after a real tap.
    NSString *text = UIPasteboard.generalPasteboard.string;
    if (text.length == 0) return;
    keyboard_paste_postInsertPayload(@{ @"text": text, @"token": NSUUID.UUID.UUIDString });
}

static void keyboard_paste_handlePreferencesChanged(CFNotificationCenterRef center, void *observer,
                                                       CFStringRef name, const void *object, CFDictionaryRef info) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if ([[KeyboardPasteConfig keyboard_paste_shared] keyboard_paste_isEnabled]) return;
        // Drop the fallback button; the keyboard process removes its own on the next pass.
        for (UIWindowScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if (![scene isKindOfClass:[UIWindowScene class]]) continue;
            for (UIWindow *window in scene.windows) {
                for (UIView *view in window.subviews) {
                    if (!objc_getAssociatedObject(view, KEYBOARDPASTE_BUTTON_KEY)) continue;
                    [view removeFromSuperview];
                    objc_setAssociatedObject(view, KEYBOARDPASTE_BUTTON_KEY, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
                }
            }
        }
    });
}

#pragma mark - Fallback button on the in-app keyboard window

static void keyboard_paste_handleFallbackTap(id self, SEL _cmd, UIButton *sender) {
    NSString *text = UIPasteboard.generalPasteboard.string;
    if (text.length == 0) return;
    keyboard_paste_postInsertPayload(@{ @"text": text, @"token": NSUUID.UUID.UUIDString });
}

static void keyboard_paste_addFallbackButton(SpringBoardRootWindowController *controller) {
    SEL viewSelector = NSSelectorFromString(@"view");
    if (![controller respondsToSelector:viewSelector]) return;
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Warc-performSelector-leaks"
    UIView *host = [controller performSelector:viewSelector];
#pragma clang diagnostic pop
    if (![host isKindOfClass:[UIView class]]) return;
    if (objc_getAssociatedObject(host, KEYBOARDPASTE_BUTTON_KEY)) return;

    CGFloat topInset = 56.0;
    if (@available(iOS 11.0, *)) topInset = MAX(topInset, host.safeAreaInsets.top);

    KeyboardPasteButton *button = [KeyboardPasteButton buttonWithType:UIButtonTypeSystem];
    button.keyboard_paste_buttonKey = @"fallback";
    button.frame = CGRectMake(host.bounds.size.width - 72.0 - 8.0, topInset + 8.0, 72.0, 34.0);
    button.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin | UIViewAutoresizingFlexibleBottomMargin;
    button.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.45];
    button.layer.cornerRadius = 8.0;
    [button setTitle:@"粘贴" forState:UIControlStateNormal];
    [button setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    button.titleLabel.font = [UIFont systemFontOfSize:14.0 weight:UIFontWeightMedium];
    button.accessibilityLabel = @"键盘快捷粘贴按钮";
    [button addTarget:controller action:NSSelectorFromString(@"keyboard_paste_fallbackTap:")
     forControlEvents:UIControlEventTouchUpInside];
    button.hidden = !UIPasteboard.generalPasteboard.hasStrings;

    objc_setAssociatedObject(host, KEYBOARDPASTE_BUTTON_KEY, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [host addSubview:button];
}

#pragma mark - Hooks

%group KeyboardPasteSpringBoardGroup

%hook SpringBoardRootWindowController

- (void)viewDidLoad {
    %orig;
    if (![[KeyboardPasteConfig keyboard_paste_shared] keyboard_paste_isEnabled]) return;
    __weak __typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        // The host view is not laid out yet when viewDidLoad returns.
        if (weakSelf) keyboard_paste_addFallbackButton(weakSelf);
    });
}

%end

%end

static void keyboard_paste_installSpringBoardHooks(void) {
    if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"]) return;
    Class keyboardClass = NSClassFromString(@"SBKeyboard");
    Class controllerClass = NSClassFromString(@"SpringBoardRootWindowController");
    if (!keyboardClass || !controllerClass) return;

    if (!class_getInstanceVariable(keyboardClass, KEYBOARDPASTE_TOKEN_KEY)) {
        class_addIvar(keyboardClass, KEYBOARDPASTE_TOKEN_KEY, sizeof(id), 0, @encode(id));
    }
    class_addMethod(keyboardClass, NSSelectorFromString(@"keyboard_paste_handleButtonTap:"),
                    (IMP)keyboard_paste_handleButtonTap, "v@:@");
    class_addMethod(controllerClass, NSSelectorFromString(@"keyboard_paste_fallbackTap:"),
                    (IMP)keyboard_paste_handleFallbackTap, "v@:@");

    %init(KeyboardPasteSpringBoardGroup);

    CFNotificationCenterRef center = CFNotificationCenterGetDarwinNotifyCenter();
    CFNotificationCenterAddObserver(center, NULL, keyboard_paste_handleInsertNotification,
        (__bridge CFStringRef)KeyboardPasteInsertNotification, NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately);
    CFNotificationCenterAddObserver(center, NULL, keyboard_paste_handlePreferencesChanged,
        (__bridge CFStringRef)KeyboardPastePreferencesChangedNotification, NULL,
        CFNotificationSuspensionBehaviorDeliverImmediately);
}

// Single entry point for both processes; each installs only its own half.
%ctor {
    @autoreleasepool {
        // Readers load a snapshot; they never write default preferences.
        [KeyboardPasteConfig keyboard_paste_shared];
    }
    NSString *bundleIdentifier = NSBundle.mainBundle.bundleIdentifier;
    if ([bundleIdentifier isEqualToString:@"com.apple.UIKitSystem"]) {
        keyboard_paste_installKeyboardHooks();
    } else if ([bundleIdentifier isEqualToString:@"com.apple.springboard"]) {
        keyboard_paste_installSpringBoardHooks();
    }
}
