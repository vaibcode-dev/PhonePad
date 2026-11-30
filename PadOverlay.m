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
    NSInteger _attachTries;
    NSTimeInterval _openedAt;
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

    NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];
    [nc addObserver:self
           selector:@selector(sceneActivated:)
               name:UISceneDidActivateNotification
             object:nil];
    [nc addObserver:self
           selector:@selector(sceneDeactivated:)
               name:UISceneWillDeactivateNotification
             object:nil];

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

- (void)sceneActivated:(NSNotification *)note {
    UIScene *scene = note.object;
    if (![scene isKindOfClass:[UIWindowScene class]]) return;
    [self attachToScene:(UIWindowScene *)scene];
}

- (void)sceneDeactivated:(NSNotification *)note {
    // Панель могла только что открыться из иконки-приложения: не закрываем
    // её на время переключения сцен между приложением и SpringBoard.
    if (_panelOpen && [NSDate timeIntervalSinceReferenceDate] - _openedAt > 2.0) {
        [self hidePanel];
    }
    if (_settings) [self hideSettings];
}

- (void)attachSoon {
    if ([self attachToActiveScene]) return;

    if (_attachTries >= 10) {
        [self attachLegacy];      // SpringBoard не отдал сцену — обычное окно
        return;
    }

    _attachTries++;
    __weak PadOverlay *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        [weakSelf attachSoon];
    });
}

- (BOOL)attachToActiveScene {
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if (![scene isKindOfClass:[UIWindowScene class]]) continue;
        if (scene.activationState != UISceneActivationStateForegroundActive) continue;
        [self attachToScene:(UIWindowScene *)scene];
        return YES;
    }
    return NO;
}

- (void)attachToScene:(UIWindowScene *)scene {
    if (_window && _window.windowScene == scene) return;
    if (_window && !_window.windowScene) return;   // уже работает окно без сцены

    if (_window) {
        _window.hidden = YES;
        _window = nil;
        _panel = nil;
        _button = nil;
        _settings = nil;
        _root = nil;
        _panelOpen = NO;
    }

    PadRootController *root = [[PadRootController alloc] init];

    PadWindow *window = [[PadWindow alloc] initWithWindowScene:scene];
    window.rootViewController = root;
    window.frame = scene.coordinateSpace.bounds;
    window.windowLevel = 10000000.0;
    window.backgroundColor = [UIColor clearColor];
    window.wantsKey = NO;
    window.hidden = NO;

    _window = window;
    _root = root;

    [self buildUI];
}

- (void)attachLegacy {
    if (_window) return;

    PadRootController *root = [[PadRootController alloc] init];

    PadWindow *window = [[PadWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    window.rootViewController = root;
    window.windowLevel = 10000000.0;
    window.backgroundColor = [UIColor clearColor];
    window.wantsKey = NO;
    window.hidden = NO;

    _window = window;
    _root = root;

    [self buildUI];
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
    if (!_window) {
        [self attachToActiveScene];
        if (!_window) return;
    }
    if (_panelOpen) return;

    _panelOpen = YES;
    _openedAt = [NSDate timeIntervalSinceReferenceDate];
    if (_button) _button.hidden = YES;

    _panel.hidden = NO;
    _panel.alpha = 0.0;
    _panel.transform = CGAffineTransformMakeScale(0.97, 0.97);
    [_panel setConnected:_client.isConnected];

    [UIView animateWithDuration:0.18
                          delay:0
                        options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
                         self->_panel.alpha = 1.0;
                         self->_panel.transform = CGAffineTransformIdentity;
                     }
                     completion:nil];

}

- (void)hidePanel {
    if (!_panelOpen) return;
    _panelOpen = NO;

    [_panel.pad reset];

    __weak PadOverlay *weakSelf = self;
    [UIView animateWithDuration:0.15
                          delay:0
                        options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
                         self->_panel.alpha = 0.0;
                     }
                     completion:^(BOOL finished) {
                         PadOverlay *s = weakSelf;
                         if (!s) return;
                         if (s->_panelOpen) return;
                         s->_panel.hidden = YES;
                         s->_panel.alpha = 1.0;
                         s->_panel.transform = CGAffineTransformIdentity;
                         if (s->_button) s->_button.hidden = NO;
                     }];

}

#pragma mark настройки

- (void)showSettings {
    if (_settings) return;
    if (!_window) {
        [self attachToActiveScene];
        if (!_window) return;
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
