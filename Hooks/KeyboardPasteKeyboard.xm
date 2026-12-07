#import <UIKit/UIKit.h>
#import <objc/runtime.h>
#import "KeyboardPasteConfig.h"
#import "KeyboardPastePrivate.h"
#import "KeyboardPasteButton.h"
#import "KeyboardPasteBridge.h"

// Runs in "UIKitSystem" (the keyboard view service), not SpringBoard: hooking SpringBoard
// or -[UIKeyboardLayoutStar layoutSubviews] has nothing to attach to.
// UIPasteboard is never queried here: on iOS 16 even hasStrings can raise the "allow paste"
// prompt from a view service. The button only requests an insert from SpringBoard.

static BOOL keyboard_paste_shouldShowButton(void) {
    return UIPasteboard.generalPasteboard.hasStrings;
}

// The row above the space bar is empty to the left of the shift key on every standard layout
// (QWERTY, 9-key, handwriting). Anchor to the shift key so no real key is covered.
static CGRect keyboard_paste_shiftKeyFrame(UIView *host) {
    for (UIView *view in host.subviews) {
        if (![view isKindOfClass:[UIKBKeyView class]]) continue;
        long long code = [view respondsToSelector:@selector(keyCode)] ? [view keyCode] : 0;
        NSString *display = [view respondsToSelector:@selector(displayString)] ? [view displayString] : nil;
        if (code == 1005 || [display.lowercaseString isEqualToString:@"shift"]) {
            return [view convertRect:view.bounds toView:host];
        }
    }
    return CGRectNull;
}

static void keyboard_paste_layoutButton(KeyboardPasteButton *button, UIView *host) {
    if (!button || !host) return;
    KeyboardPasteConfig *config = [KeyboardPasteConfig keyboard_paste_shared];
    CGFloat margin = MAX(0.0, [[config keyboard_paste_valueForKey:@"leftMargin" defaultValue:@(4)] doubleValue]);
    CGFloat maximumWidth = MAX(44.0, [[config keyboard_paste_valueForKey:@"maxWidth" defaultValue:@(76)] doubleValue]);
    id title = [config keyboard_paste_valueForKey:@"buttonTitle" defaultValue:@"粘贴"];
    if (![title isKindOfClass:[NSString class]] || [title length] == 0) title = @"粘贴";
    [button setTitle:title forState:UIControlStateNormal];

    CGRect shift = keyboard_paste_shiftKeyFrame(host);
    CGRect frame;
    if (CGRectIsNull(shift)) {
        frame = CGRectMake(margin, margin, maximumWidth, 36.0);
    } else {
        CGFloat width = MIN(maximumWidth, CGRectGetMinX(shift) - margin * 2.0 - 4.0);
        frame = CGRectMake(margin, CGRectGetMinY(shift), MAX(width, 44.0), CGRectGetHeight(shift));
    }
    button.frame = CGRectIntegral(frame);
}

static void keyboard_paste_syncButton(UIView *host) {
    if (!host) return;
    KeyboardPasteButton *button = objc_getAssociatedObject(host, KEYBOARDPASTE_BUTTON_KEY);
    BOOL visible = [[KeyboardPasteConfig keyboard_paste_shared] keyboard_paste_isEnabled]
                && keyboard_paste_shouldShowButton();
    if (!visible) {
        [button removeFromSuperview];
        objc_setAssociatedObject(host, KEYBOARDPASTE_BUTTON_KEY, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        return;
    }
    if (button) {
        keyboard_paste_layoutButton(button, host);
        return;
    }

    button = [KeyboardPasteButton buttonWithType:UIButtonTypeSystem];
    button.keyboard_paste_buttonKey = @"paste";
    button.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.18];
    button.layer.cornerRadius = 6.0;
    button.clipsToBounds = YES;
    button.titleLabel.font = [UIFont systemFontOfSize:15.0 weight:UIFontWeightMedium];
    [button setTitleColor:[UIColor labelColor] forState:UIControlStateNormal];
    button.accessibilityLabel = @"键盘快捷粘贴";
    [button addTarget:nil action:@selector(keyboard_paste_handleButtonTap:)
     forControlEvents:UIControlEventTouchUpInside];

    objc_setAssociatedObject(host, KEYBOARDPASTE_BUTTON_KEY, button, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [host addSubview:button];
    keyboard_paste_layoutButton(button, host);

    // Child frames are final only after the host finishes its own layout pass.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.05 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (button.superview == host) keyboard_paste_layoutButton(button, host);
    });
}

static UIView *keyboard_paste_keyboardHost(id layout) {
    id keyplane = [layout respondsToSelector:@selector(keyplane)] ? [layout valueForKey:@"keyplane"] : nil;
    if ([keyplane isKindOfClass:[UIKBKeyplaneView class]]) {
        UIKBKeyplaneView *view = keyplane;
        UIView *host = [view respondsToSelector:@selector(hostView)] ? [view hostView] : nil;
        if (host) return host;
    }
    return [keyplane isKindOfClass:[UIView class]] ? keyplane : nil;
}

#pragma mark - Hooks

%group KeyboardPasteKeyboardGroup

%hook UIKeyboardLayoutStar

- (void)layoutSubviews {
    %orig;
    // Defer: nested subview frames are final only after the host's own layout pass.
    dispatch_async(dispatch_get_main_queue(), ^{
        keyboard_paste_syncButton(keyboard_paste_keyboardHost(self));
    });
}

%end

%end

%group KeyboardPasteKeyplaneGroup

%hook UIKBKeyplaneView

- (void)layoutSubviews {
    %orig;
    KeyboardPasteButton *button = objc_getAssociatedObject(self, KEYBOARDPASTE_BUTTON_KEY);
    if (button) keyboard_paste_layoutButton(button, self);
}

%end

%end

static void keyboard_paste_installKeyboardHooks(void) {
    if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.UIKitSystem"]) return;
    %init(KeyboardPasteKeyboardGroup);
    %init(KeyboardPasteKeyplaneGroup);
}
