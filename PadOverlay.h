#import <UIKit/UIKit.h>

// Оверлей поверх SpringBoard и всех приложений:
// плавающая кнопка -> полноэкранный тачпад.
@interface PadOverlay : NSObject

+ (instancetype)shared;

- (void)install;
- (void)showPanel;
- (void)hidePanel;

@end
