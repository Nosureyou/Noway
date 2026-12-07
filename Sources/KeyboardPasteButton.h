#import <UIKit/UIKit.h>

// Owned by the keyboard view service (UIKitSystem): only evaluates clipboard presence.
// The SpringBoard instance is the fallback button on the in-app keyboard window.
@interface KeyboardPasteButton : UIButton
@property (nonatomic, copy) NSString *keyboard_paste_buttonKey;
@end
