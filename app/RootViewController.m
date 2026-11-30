#import "RootViewController.h"

#import <stdlib.h>

#import "PadClient.h"
#import "PadSettings.h"
#import "PadView.h"

static NSString *const kSensKey = @"PhonePadSens";

static const CGFloat kHeaderHeight = 58.0;

@interface RootViewController ()

@property (nonatomic, strong) UIView *header;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UIView *dot;
@property (nonatomic, strong) UILabel *statusLabel;
@property (nonatomic, strong) UIButton *settingsButton;
@property (nonatomic, strong) UIButton *exitButton;
@property (nonatomic, strong) UIView *separator;

@property (nonatomic, strong) PadView *pad;
@property (nonatomic, strong) UILabel *hint;

@property (nonatomic, strong) PadSettingsView *settings;

@property (nonatomic, assign) NSInteger hintGen;

@end

@implementation RootViewController

- (void)viewDidLoad {
    [super viewDidLoad];

    self.view.backgroundColor = [UIColor colorWithRed:0.043 green:0.047
                                                  blue:0.063 alpha:1.0];

    [self buildHeader];
    [self buildPad];
    [self buildHint];

    __weak RootViewController *weakSelf = self;
    [PadClient shared].statusBlock = ^(BOOL connected) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [weakSelf refreshStatus];
        });
    };

    [self refreshStatus];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];

    [UIApplication sharedApplication].idleTimerDisabled = YES;
    [[PadClient shared] start];
    [self refreshStatus];
}

- (void)viewWillDisappear:(BOOL)animated {
    [super viewWillDisappear:animated];

    [UIApplication sharedApplication].idleTimerDisabled = NO;
    [self.pad reset];
}

- (UIStatusBarStyle)preferredStatusBarStyle {
    return UIStatusBarStyleLightContent;
}

#pragma mark - сборка интерфейса

- (void)buildHeader {
    self.header = [[UIView alloc] initWithFrame:CGRectZero];
    self.header.backgroundColor = [UIColor colorWithRed:0.055 green:0.06
                                                   blue:0.078 alpha:1.0];
    [self.view addSubview:self.header];

    self.titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.titleLabel.text = @"PhonePad";
    self.titleLabel.textColor = [UIColor colorWithWhite:0.96 alpha:1.0];
    self.titleLabel.font = [UIFont boldSystemFontOfSize:20.0];
    [self.header addSubview:self.titleLabel];

    self.dot = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 8, 8)];
    self.dot.layer.cornerRadius = 4.0;
    self.dot.backgroundColor = [UIColor colorWithRed:0.85 green:0.3 blue:0.3 alpha:1.0];
    [self.header addSubview:self.dot];

    self.statusLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    self.statusLabel.text = @"нет связи";
    self.statusLabel.textColor = [UIColor colorWithWhite:0.62 alpha:1.0];
    self.statusLabel.font = [UIFont systemFontOfSize:12.5];
    self.statusLabel.lineBreakMode = NSLineBreakByTruncatingTail;
    [self.header addSubview:self.statusLabel];

    self.settingsButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.settingsButton setTitle:@"Настройки" forState:UIControlStateNormal];
    [self.settingsButton setTitleColor:[UIColor colorWithWhite:0.88 alpha:1.0]
                              forState:UIControlStateNormal];
    self.settingsButton.titleLabel.font = [UIFont systemFontOfSize:13.5];
    self.settingsButton.backgroundColor = [UIColor colorWithWhite:0.16 alpha:1.0];
    self.settingsButton.layer.cornerRadius = 16.0;
    [self.settingsButton addTarget:self
                            action:@selector(settingsTapped)
                  forControlEvents:UIControlEventTouchUpInside];
    [self.header addSubview:self.settingsButton];

    // Видимый выход: в автономном режиме (без твика) это единственный
    // способ закрыть тачпад, кроме трёх пальцев. Без него экран кажется
    // «залипшим».
    self.exitButton = [UIButton buttonWithType:UIButtonTypeSystem];
    [self.exitButton setTitle:@"Выйти" forState:UIControlStateNormal];
    [self.exitButton setTitleColor:[UIColor whiteColor]
                          forState:UIControlStateNormal];
    self.exitButton.titleLabel.font = [UIFont boldSystemFontOfSize:13.5];
    self.exitButton.backgroundColor =
        [UIColor colorWithRed:0.85 green:0.25 blue:0.25 alpha:1.0];
    self.exitButton.layer.cornerRadius = 16.0;
    [self.exitButton addTarget:self
                        action:@selector(exitTapped)
              forControlEvents:UIControlEventTouchUpInside];
    [self.header addSubview:self.exitButton];

    self.separator = [[UIView alloc] initWithFrame:CGRectZero];
    self.separator.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.06];
    [self.view addSubview:self.separator];
}

- (void)buildPad {
    self.pad = [[PadView alloc] initWithFrame:CGRectZero];
    self.pad.client = [PadClient shared];

    // Тот же домен, что у твика: чувствительность задаётся один раз.
    NSUserDefaults *defaults =
        [[NSUserDefaults alloc] initWithSuiteName:@"com.vaibcode.phonepad"];
    CGFloat s = [defaults doubleForKey:kSensKey];
    if (s < 0.3 || s > 6.0) s = 1.8;
    self.pad.sensitivity = s;

    __weak RootViewController *weakSelf = self;
    self.pad.onActivity = ^{ [weakSelf hideHint]; };
    self.pad.onCloseRequest = ^{ exit(0); };

    [self.view addSubview:self.pad];
}

- (void)buildHint {
    self.hint = [[UILabel alloc] initWithFrame:CGRectZero];
    self.hint.numberOfLines = 0;
    self.hint.textAlignment = NSTextAlignmentCenter;
    self.hint.textColor = [UIColor colorWithWhite:0.55 alpha:1.0];
    self.hint.font = [UIFont systemFontOfSize:12.5];
    self.hint.text = @"води пальцем — курсор\n"
                     @"тап — клик · два пальца — прокрутка\n"
                     @"два пальца тап — правый клик\n"
                     @"держи 0,5 с — перетаскивание\n"
                     @"3 пальца — выйти";
    self.hint.userInteractionEnabled = NO;
    [self.view addSubview:self.hint];
}

#pragma mark - раскладка

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];

    CGFloat w = self.view.bounds.size.width;
    CGFloat h = self.view.bounds.size.height;
    CGFloat safeTop = self.view.safeAreaInsets.top;
    CGFloat safeBottom = self.view.safeAreaInsets.bottom;

    CGFloat barH = safeTop + kHeaderHeight;
    self.header.frame = CGRectMake(0, 0, w, barH);
    self.separator.frame = CGRectMake(0, barH, w, 0.5);

    CGFloat midY = safeTop + kHeaderHeight / 2.0;

    self.titleLabel.frame = CGRectMake(20, safeTop + 8, 130, 26);

    CGSize gearSize = CGSizeMake(104, 32);
    self.settingsButton.frame =
        CGRectMake(w - 20 - gearSize.width, midY - gearSize.height / 2.0,
                   gearSize.width, gearSize.height);

    CGSize exitSize = CGSizeMake(78, 32);
    self.exitButton.frame =
        CGRectMake(self.settingsButton.frame.origin.x - 8 - exitSize.width,
                   midY - exitSize.height / 2.0,
                   exitSize.width, exitSize.height);

    self.dot.frame = CGRectMake(21, safeTop + 40, 8, 8);
    self.statusLabel.frame = CGRectMake(35, safeTop + 34,
                                        w - 35 - 20, 18);

    self.pad.frame = CGRectMake(0, barH, w, h - barH);

    CGFloat hintH = 94.0;
    self.hint.frame = CGRectMake(16, h - safeBottom - hintH - 10,
                                 w - 32, hintH);
}

#pragma mark - статус

- (void)refreshStatus {
    PadClient *c = [PadClient shared];
    BOOL connected = c.isConnected;

    self.dot.backgroundColor = connected
        ? [UIColor colorWithRed:0.24 green:0.86 blue:0.52 alpha:1.0]
        : [UIColor colorWithRed:0.85 green:0.3 blue:0.3 alpha:1.0];

    if (connected) {
        self.statusLabel.text =
            [NSString stringWithFormat:@"на связи · %@", c.host];
    } else if ([c hasManualHost]) {
        self.statusLabel.text = @"нет связи · адрес задан вручную";
    } else {
        self.statusLabel.text = @"нет связи · ищу ПК";
    }

    if (self.settings) {
        [self.settings updateConnected:connected
                                  host:c.host
                                  port:c.port
                                manual:[c hasManualHost]];
    }
}

#pragma mark - подсказка

- (void)hideHint {
    if (self.hint.alpha == 0.0) return;

    [UIView animateWithDuration:0.3 animations:^{
        self.hint.alpha = 0.0;
    }];

    NSInteger gen = ++self.hintGen;
    __weak RootViewController *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(6 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        RootViewController *s = weakSelf;
        if (!s || gen != s.hintGen) return;
        [UIView animateWithDuration:0.4 animations:^{
            s.hint.alpha = 1.0;
        }];
    });
}

#pragma mark - настройки

- (void)exitTapped {
    exit(0);
}

- (void)settingsTapped {
    if (self.settings) return;

    PadSettingsView *settings =
        [[PadSettingsView alloc] initWithFrame:self.view.bounds];
    settings.autoresizingMask = UIViewAutoresizingFlexibleWidth |
                                UIViewAutoresizingFlexibleHeight;

    __weak RootViewController *weakSelf = self;
    settings.onClose = ^{ [weakSelf hideSettings]; };
    settings.onRediscover = ^{
        RootViewController *s = weakSelf;
        if (!s) return;
        [[PadClient shared] clearHost];
        [s refreshStatus];
    };
    settings.onSave = ^(NSString *host, uint16_t port) {
        RootViewController *s = weakSelf;
        if (!s) return;
        [[PadClient shared] setHost:host port:port];
        [s refreshStatus];
    };

    [self.view addSubview:settings];
    self.settings = settings;

    PadClient *c = [PadClient shared];
    [settings updateConnected:c.isConnected
                         host:c.host
                         port:c.port
                       manual:[c hasManualHost]];
}

- (void)hideSettings {
    if (!self.settings) return;
    [self.settings removeFromSuperview];
    self.settings = nil;
}

@end
