#import <UIKit/UIKit.h>
#import "PadOverlay.h"

// Твик живёт в SpringBoard: его окно видно поверх любых приложений.
%hook SpringBoard

- (void)applicationDidFinishLaunching:(id)application {
    %orig;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [[PadOverlay shared] install];
    });
}

%end

// Страховка: если SpringBoard по какой-то причине не вызвал метод выше.
%ctor {
    @autoreleasepool {
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3.0 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            [[PadOverlay shared] install];
        });
    }
}
