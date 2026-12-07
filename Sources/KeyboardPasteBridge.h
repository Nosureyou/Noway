#import <UIKit/UIKit.h>

// Control channel between the keyboard process (UIKitSystem) and SpringBoard.
// Real insertions need the first responder owned by the foreground app, which the
// keyboard process cannot reach, so it hands the request over by Darwin notification.
// Encoding: base64(UTF-8 JSON) prefixed with "1:".

static NSString * const KeyboardPasteInsertNotification = @"com.keyboardpaste.insert";
static NSString * const KeyboardPastePreferencesChangedNotification = @"com.keyboardpaste.preferences-changed";

// Associated-object / ivar key for the injected button on keyboards and the fallback host.
#define KEYBOARDPASTE_BUTTON_KEY "keyboardpaste.button"
// Ivar key holding the last handled request token on SBKeyboard (added at runtime).
#define KEYBOARDPASTE_TOKEN_KEY "keyboardpaste.token"

static inline void keyboard_paste_postInsertPayload(NSDictionary *payload) {
    NSData *data = [NSJSONSerialization dataWithJSONObject:payload options:0 error:NULL];
    if (!data) return;
    NSString *encoded = [@"1:" stringByAppendingString:[data base64EncodedStringWithOptions:0]];
    CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
        (__bridge CFStringRef)KeyboardPasteInsertNotification,
        (__bridge const void *)encoded, NULL, true);
}

static inline NSDictionary *keyboard_paste_insertPayloadFromBase64(NSString *raw) {
    if (![raw isKindOfClass:[NSString class]] || ![raw hasPrefix:@"1:"]) return nil;
    NSData *data = [[NSData alloc] initWithBase64EncodedString:[raw substringFromIndex:2] options:0];
    id decoded = data ? [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL] : nil;
    return [decoded isKindOfClass:[NSDictionary class]] ? decoded : nil;
}
