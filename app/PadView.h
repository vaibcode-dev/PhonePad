#import <UIKit/UIKit.h>

#import "PadClient.h"

// Полноэкранная площадка тачпада.
@interface PadView : UIView

@property (nonatomic, strong) PadClient *client;
@property (nonatomic, assign) CGFloat sensitivity;   // по умолчанию 1.8
@property (nonatomic, copy) void (^onActivity)(void);
@property (nonatomic, copy) void (^onCloseRequest)(void);   // 3 пальца — закрыть

- (void)reset;      // отпустить зажатое и сбросить состояние

@end
