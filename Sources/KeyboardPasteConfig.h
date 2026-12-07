#pragma once

#import <Foundation/Foundation.h>

@interface KeyboardPasteConfig : NSObject
+ (instancetype)keyboard_paste_shared;
- (BOOL)keyboard_paste_isEnabled;
- (id)keyboard_paste_valueForKey:(NSString *)key defaultValue:(id)defaultValue;
- (void)keyboard_paste_reload;
@end
