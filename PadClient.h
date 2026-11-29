#import <Foundation/Foundation.h>

typedef void (^PadStatusBlock)(BOOL connected);

// Клиент к серверу trackpad на ПК: построчный JSON по TCP.
// Если адрес не задан вручную, сначала ищет ПК широковещательным UDP.
@interface PadClient : NSObject

@property (nonatomic, copy) PadStatusBlock statusBlock;

+ (instancetype)shared;

- (NSString *)host;          // текущий адрес (может быть найден автоматически)
- (uint16_t)port;
- (BOOL)isConnected;
- (BOOL)hasManualHost;       // адрес задан вручную, автопоиск выключен

- (void)start;
- (void)stop;
- (void)reconnect;           // переподключиться и заново найти ПК
- (void)setHost:(NSString *)host port:(uint16_t)port;
- (void)clearHost;           // вернуться к автопоиску

- (void)sendEvent:(NSDictionary *)event;

@end
