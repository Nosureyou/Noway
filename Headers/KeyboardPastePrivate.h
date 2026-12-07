#pragma once

#import <UIKit/UIKit.h>

// Declare only private interfaces confirmed on the target iOS version (iOS 16).

// SpringBoard's host window for a connected keyboard. `owner` is the first responder
// of the foreground app that the keyboard currently feeds.
@interface SBKeyboard : UIWindow
@property (nonatomic, weak) UIResponder *owner;
@end

// SpringBoard's root window controller (present in both default and floating style).
@interface SpringBoardRootWindowController : NSObject
@end

// UIKit keyboard internals inside the "UIKitSystem" view service.
@interface UIKBKeyplaneView : UIView
- (UIView *)hostView;
@end

@interface UIKBKeyView : UIView
- (NSString *)displayString;
- (long long)keyCode;
@end
