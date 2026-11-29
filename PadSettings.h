#import <UIKit/UIKit.h>

// Карточка настроек PhonePad: адрес ПК, поиск, ручной ввод.
@interface PadSettingsView : UIView

@property (nonatomic, copy) void (^onClose)(void);
@property (nonatomic, copy) void (^onRediscover)(void);
@property (nonatomic, copy) void (^onSave)(NSString *host, uint16_t port);

- (void)updateConnected:(BOOL)connected
                   host:(NSString *)host
                   port:(uint16_t)port
                 manual:(BOOL)manual;

@end
