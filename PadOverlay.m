#import "PadOverlay.h"

#import "PadClient.h"
#import "PadView.h"
#import "PadSettings.h"

static NSString *const kBtnXKey = @"PhonePadBtnX";
static NSString *const kBtnYKey = @"PhonePadBtnY";
static NSString *const kSensKey = @"PhonePadSens";

#pragma mark - окно и корневой вид

@interface PadWindow : UIWindow
@property (nonatomic, assign) BOOL wantsKey;
@end

@implementation PadWindow
- (BOOL)canBecomeKeyWindow {
    return self.wantsKey;
}
@end


@interface PadRootView : UIView
@property (nonatomic, copy) void (^onLayout)(void);
@end

@implementation PadRootView

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
    UIView *hit = [super hitTest:point withEvent:event];
    return (hit == self) ? nil : hit;      // пустые места пропускаем в приложение
}

- (void)layoutSubviews {
    [super layoutSubviews];
    if (self.onLayout) self.onLayout();
}

@end


@interface PadRootController : UIViewController
@end

@implementation PadRootController

- (void)loadView {
    PadRootView *v = [[PadRootView alloc] initWithFrame:[UIScreen mainScreen].bounds];
    v.backgroundColor = [UIColor clearColor];
    self.view = v;
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    return UIStatusBarStyleLightContent;
}

@end

#pragma mark - связь с иконкой-приложением

// Иконка PhonePad на домашнем экране — обычное приложение. Оно посылает
// Darwin-уведомления, а твик в SpringBoard их ловит и открывает тачпад.
// ping/pong нужны приложению, чтобы понять, установлен ли твик.
static void PadNotifyCallback(CFNotificationCenterRef center, void *observer,
                              CFNotificationName name, const void *object,
                              CFDictionaryRef userInfo) {
    if (!name) return;

    NSString *note = (__bridge NSString *)name;
    PadOverlay *overlay = (__bridge PadOverlay *)observer;

    dispatch_async(dispatch_get_main_queue(), ^{
        if ([note isEqualToString:@"com.vaibcode.phonepad.ping"]) {
            CFNotificationCenterPostNotification(
                CFNotificationCenterGetDarwinNotifyCenter(),
                CFSTR("com.vaibcode.phonepad.pong"), NULL, NULL, TRUE);
        } else if ([note isEqualToString:@"com.vaibcode.phonepad.open"]) {
            [overlay showPanel];
        } else if ([note isEqualToString:@"com.vaibcode.phonepad.close"]) {
            [overlay hidePanel];
        }
    });
}

#pragma mark - оверлей

@implementation PadOverlay {
    PadClient *_client;
    PadWindow *_window;
    PadRootController *_root;
    PadPanelView *_panel;
    PadButton *_button;
    PadSettingsView *_settings;

    BOOL _installed;
    BOOL _panelOpen;
    BOOL _wantOpen;
    NSInteger _attachTries;
}

+ (instancetype)shared {
    static PadOverlay *overlay = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        overlay = [[PadOverlay alloc] init];
    });
    return overlay;
}

- (NSUserDefaults *)defaults {
    return [[NSUserDefaults alloc] initWithSuiteName:@"com.vaibcode.phonepad"];
}

#pragma mark установка

- (void)install {
    if (_installed) return;
    _installed = YES;

    _client = [PadClient shared];

    __weak PadOverlay *weakSelf = self;
    _client.statusBlock = ^(BOOL connected) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf statusChanged:connected];
        });
    };

    [_client start];

    CFNotificationCenterRef darwin = CFNotificationCenterGetDarwinNotifyCenter();
    NSArray *notes = @[ @"com.vaibcode.phonepad.ping",
                        @"com.vaibcode.phonepad.open",
                        @"com.vaibcode.phonepad.close" ];
    for (NSString *note in notes) {
        CFNotificationCenterAddObserver(darwin, (__bridge void *)self,
                                        PadNotifyCallback,
                                        (__bridge CFStringRef)note,
                                        NULL,
                                        CFNotificationSuspensionBehaviorDeliverImmediately);
    }

    [self attachSoon];
}

#pragma mark окно

// Сцена самого SpringBoard (домашний экран). Окно в этой сцене живёт
// независимо от того, какое приложение открыто, и не пропадает, когда
// закрывается приложение-иконка. Привязка к чужой сцене (приложения) как раз
// и оставляла невидимое окно поверх домашнего экрана.
static UIWindowScene *PadHomeScene(void) {
    UIApplication *app = [UIApplication sharedApplication];

    // У SpringBoard есть собственное окно — домашний экран/статус-бар.
    // Вызов через id: свойство window у делегата помечено deprecated,
    // а нам нужна именно сцена SpringBoard.
    id delegate = app.delegate;
    if ([delegate respondsToSelector:@selector(window)]) {
        UIWindow *w = [delegate window];
        if (w.windowScene) return w.windowScene;
    }

    for (UIScene *s in app.connectedScenes) {
        if (![s isKindOfClass:[UIWindowScene class]]) continue;
        if (s.activationState == UISceneActivationStateForegroundActive)
            return (UIWindowScene *)s;
    }
    return nil;
}

- (void)attachSoon {
    if (_window) return;

    UIWindowScene *scene = PadHomeScene();
    if (scene) {
        [self attachToScene:scene];
        return;
    }

    if (_attachTries >= 60) {          // ~15 секунд
        [self attachLegacy];           // сцены нет — обычное окно
        return;
    }

    _attachTries++;
    __weak PadOverlay *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [weakSelf attachSoon];
    });
}

- (void)attachToScene:(UIWindowScene *)scene {
    if (_window) return;

    PadRootController *root = [[PadRootController alloc] init];

    PadWindow *window = [[PadWindow alloc] initWithWindowScene:scene];
    window.rootViewController = root;
    window.frame = scene.coordinateSpace.bounds;
    window.windowLevel = 10000000.0;
    window.backgroundColor = [UIColor clearColor];
    window.opaque = NO;
    window.wantsKey = NO;
    // Скрытое окно не перехватывает касания вообще. Показываем его только
    // в presentPanel, когда тачпад действительно открыт.
    window.userInteractionEnabled = NO;
    window.hidden = YES;

    _window = window;
    _root = root;

    [self buildUI];

    if (_wantOpen) [self presentPanel];
}

- (void)attachLegacy {
    if (_window) return;

    PadRootController *root = [[PadRootController alloc] init];

    PadWindow *window = [[PadWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    window.rootViewController = root;
    window.windowLevel = 10000000.0;
    window.backgroundColor = [UIColor clearColor];
    window.opaque = NO;
    window.wantsKey = NO;
    window.userInteractionEnabled = NO;
    window.hidden = YES;

    _window = window;
    _root = root;

    [self buildUI];

    if (_wantOpen) [self presentPanel];
}

- (void)buildUI {
    if (!_root) return;

    CGRect bounds = _root.view.bounds;
    __weak PadOverlay *weakSelf = self;

    // Плавающей кнопки больше нет: тачпад открывается иконкой-приложением
    // через Darwin-уведомление com.vaibcode.phonepad.open.
    _button = nil;

    PadPanelView *panel = [[PadPanelView alloc] initWithFrame:bounds];
    panel.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                             UIViewAutoresizingFlexibleHeight;
    panel.hidden = YES;
    panel.pad.client = _client;
    panel.pad.sensitivity = [self sensitivity];
    panel.pad.onCloseRequest = ^{ [weakSelf hidePanel]; };
    panel.onClose = ^{ [weakSelf hidePanel]; };
    panel.onSettings = ^{ [weakSelf showSettings]; };
    [_root.view addSubview:panel];
    [panel setConnected:_client.isConnected];
    _panel = panel;

    if ([_root.view isKindOfClass:[PadRootView class]]) {
        PadRootView *rv = (PadRootView *)_root.view;
        rv.onLayout = ^{ [weakSelf layoutChanged]; };
    }
}

- (void)layoutChanged {
    if (!_root) return;
    CGRect bounds = _root.view.bounds;

    if (_panel) {
        _panel.frame = bounds;
    }
    if (_settings) {
        _settings.frame = bounds;
    }
    if (_button && !_panelOpen) {
        [_button placeAtFraction:[self buttonFraction] inBounds:bounds animated:NO];
    }
}

#pragma mark панель

- (void)showPanel {
    _wantOpen = YES;

    if (!_window) {
        // Окна ещё нет (SpringBoard только запустился) — привяжемся и
        // покажем панель, как только появится сцена.
        [self attachSoon];
        return;
    }

    [self presentPanel];
}

- (void)presentPanel {
    if (!_window || !_panel) return;
    if (_panelOpen && !_window.hidden) return;

    _panelOpen = YES;

    // Без анимации: меньше шансов, что панель «застрянет» невидимой.
    _panel.hidden = NO;
    _panel.alpha = 1.0;
    _panel.transform = CGAffineTransformIdentity;
    [_panel setConnected:_client.isConnected];

    _window.userInteractionEnabled = YES;
    _window.hidden = NO;
}

- (void)hidePanel {
    _wantOpen = NO;
    _panelOpen = NO;

    if (_panel) {
        [_panel.pad reset];
        _panel.hidden = YES;
        _panel.alpha = 1.0;
        _panel.transform = CGAffineTransformIdentity;
    }

    [self hideSettings];

    if (_window) {
        // hidden = YES — жёсткая гарантия: закрытый тачпад не ловит касания
        // и не мешает домашнему экрану и приложениям.
        _window.userInteractionEnabled = NO;
        _window.hidden = YES;
    }
}

#pragma mark настройки

- (void)showSettings {
    if (_settings) return;
    if (!_window) {
        [self attachSoon];
        return;
    }

    PadSettingsView *settings = [[PadSettingsView alloc] initWithFrame:_root.view.bounds];
    settings.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                                UIViewAutoresizingFlexibleHeight;

    __weak PadOverlay *weakSelf = self;
    settings.onClose = ^{ [weakSelf hideSettings]; };
    settings.onRediscover = ^{ [weakSelf rediscover]; };
    settings.onSave = ^(NSString *host, uint16_t port) {
        PadOverlay *s = weakSelf;
        if (!s) return;
        [s->_client setHost:host port:port];
        [s refreshSettings];
    };

    [_root.view addSubview:settings];
    _settings = settings;

    [settings updateConnected:_client.isConnected
                          host:_client.host
                          port:_client.port
                        manual:[_client hasManualHost]];

}

- (void)hideSettings {
    if (!_settings) return;
    [_settings removeFromSuperview];
    _settings = nil;
}

- (void)refreshSettings {
    if (!_settings) return;
    [_settings updateConnected:_client.isConnected
                          host:_client.host
                          port:_client.port
                        manual:[_client hasManualHost]];
}

- (void)rediscover {
    [_client clearHost];
    [self refreshSettings];
}

- (void)statusChanged:(BOOL)connected {
    [_panel setConnected:connected];
    [self refreshSettings];
}

#pragma mark память настроек

- (CGFloat)sensitivity {
    CGFloat s = [[self defaults] doubleForKey:kSensKey];
    if (s < 0.3 || s > 6.0) s = 1.8;
    return s;
}

- (CGPoint)buttonFraction {
    NSUserDefaults *d = [self defaults];
    id x = [d objectForKey:kBtnXKey];
    id y = [d objectForKey:kBtnYKey];
    if (!x || !y) return CGPointMake(0.93, 0.68);

    CGFloat fx = [x doubleValue];
    CGFloat fy = [y doubleValue];
    fx = MAX(0.0, MIN(1.0, fx));
    fy = MAX(0.0, MIN(1.0, fy));
    return CGPointMake(fx, fy);
}

- (void)saveButtonCenter:(CGPoint)center {
    if (!_root) return;

    CGSize b = _root.view.bounds.size;
    CGFloat margin = 8.0 + 29.0;

    CGFloat spanX = MAX(1.0, b.width - margin * 2.0);
    CGFloat spanY = MAX(1.0, b.height - margin * 2.0);

    CGFloat fx = (center.x - margin) / spanX;
    CGFloat fy = (center.y - margin) / spanY;
    fx = MAX(0.0, MIN(1.0, fx));
    fy = MAX(0.0, MIN(1.0, fy));

    NSUserDefaults *d = [self defaults];
    [d setDouble:fx forKey:kBtnXKey];
    [d setDouble:fy forKey:kBtnYKey];
    [d synchronize];
}

@end
