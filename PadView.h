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


// Плавающая круглая кнопка.
@interface PadButton : UIView

@property (nonatomic, copy) void (^onTap)(void);
@property (nonatomic, copy) void (^onLongPress)(void);
@property (nonatomic, copy) void (^onMoved)(CGPoint center);

- (void)placeAtFraction:(CGPoint)fraction inBounds:(CGRect)bounds animated:(BOOL)animated;

@end


// Панель тачпада: шапка, площадка, подсказка.
@interface PadPanelView : UIView

@property (nonatomic, strong) PadView *pad;
@property (nonatomic, copy) void (^onClose)(void);
@property (nonatomic, copy) void (^onSettings)(void);

- (void)setConnected:(BOOL)connected;

@end
