#import "PadSettings.h"

#import <math.h>

#pragma mark - клавиатура для адреса

@interface PadKeypadView : UIView
- (instancetype)initWithTitle:(NSString *)title
                        value:(NSString *)value
                      numeric:(BOOL)numeric;
@property (nonatomic, copy) void (^onDone)(NSString *value);
@property (nonatomic, copy) void (^onCancel)(void);
@end

@implementation PadKeypadView {
    UILabel *_titleLabel;
    UILabel *_valueLabel;
    UIView *_card;
    NSMutableArray<UIButton *> *_keys;
    UIButton *_cancelBtn;
    UIButton *_doneBtn;
    NSString *_value;
    BOOL _numeric;
}

- (instancetype)initWithTitle:(NSString *)title
                        value:(NSString *)value
                      numeric:(BOOL)numeric {
    self = [super initWithFrame:CGRectZero];
    if (!self) return nil;

    _value = [value copy] ?: @"";
    _numeric = numeric;
    _keys = [NSMutableArray array];

    self.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.55];

    _card = [[UIView alloc] initWithFrame:CGRectZero];
    _card.backgroundColor = [UIColor colorWithWhite:0.09 alpha:1.0];
    _card.layer.cornerRadius = 16.0;
    _card.layer.borderWidth = 1.0;
    _card.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.12].CGColor;
    [self addSubview:_card];

    _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _titleLabel.text = title;
    _titleLabel.textColor = [UIColor colorWithWhite:0.72 alpha:1.0];
    _titleLabel.font = [UIFont systemFontOfSize:14.0];
    [_card addSubview:_titleLabel];

    _valueLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _valueLabel.text = _value;
    _valueLabel.textAlignment = NSTextAlignmentCenter;
    _valueLabel.textColor = [UIColor whiteColor];
    _valueLabel.font = [UIFont monospacedDigitSystemFontOfSize:26.0
                                                        weight:UIFontWeightMedium];
    _valueLabel.adjustsFontSizeToFitWidth = YES;
    _valueLabel.minimumScaleFactor = 0.5;
    _valueLabel.backgroundColor = [UIColor colorWithWhite:0.02 alpha:1.0];
    _valueLabel.layer.cornerRadius = 10.0;
    _valueLabel.layer.masksToBounds = YES;
    [_card addSubview:_valueLabel];

    NSArray *titles = @[ @"1", @"2", @"3", @"4", @"5", @"6",
                         @"7", @"8", @"9", @".", @"0", @"⌫" ];

    for (NSUInteger i = 0; i < titles.count; i++) {
        NSString *t = titles[i];
        UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
        [b setTitle:t forState:UIControlStateNormal];
        [b setTitleColor:[UIColor colorWithWhite:0.95 alpha:1.0]
                forState:UIControlStateNormal];
        b.titleLabel.font = [UIFont systemFontOfSize:24.0];
        b.backgroundColor = [UIColor colorWithWhite:0.18 alpha:1.0];
        b.layer.cornerRadius = 10.0;
        b.tag = (NSInteger)i;
        if ([t isEqualToString:@"."] && _numeric) b.hidden = YES;
        [b addTarget:self action:@selector(keyTapped:)
    forControlEvents:UIControlEventTouchUpInside];
        [_card addSubview:b];
        [_keys addObject:b];
    }

    _cancelBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [_cancelBtn setTitle:@"Отмена" forState:UIControlStateNormal];
    [_cancelBtn setTitleColor:[UIColor colorWithWhite:0.75 alpha:1.0]
                     forState:UIControlStateNormal];
    _cancelBtn.titleLabel.font = [UIFont systemFontOfSize:16.0];
    _cancelBtn.backgroundColor = [UIColor colorWithWhite:0.16 alpha:1.0];
    _cancelBtn.layer.cornerRadius = 12.0;
    [_cancelBtn addTarget:self action:@selector(cancelTapped)
         forControlEvents:UIControlEventTouchUpInside];
    [_card addSubview:_cancelBtn];

    _doneBtn = [UIButton buttonWithType:UIButtonTypeSystem];
    [_doneBtn setTitle:@"Готово" forState:UIControlStateNormal];
    [_doneBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    _doneBtn.titleLabel.font = [UIFont boldSystemFontOfSize:16.0];
    _doneBtn.backgroundColor = [UIColor colorWithRed:0.18 green:0.62 blue:0.38 alpha:1.0];
    _doneBtn.layer.cornerRadius = 12.0;
    [_doneBtn addTarget:self action:@selector(doneTapped)
       forControlEvents:UIControlEventTouchUpInside];
    [_card addSubview:_doneBtn];

    return self;
}

- (void)keyTapped:(UIButton *)sender {
    NSString *t = sender.titleLabel.text;

    if ([t isEqualToString:@"⌫"]) {
        if (_value.length) _value = [_value substringToIndex:_value.length - 1];
        _valueLabel.text = _value;
        return;
    }

    if ([t isEqualToString:@"."]) {
        if (_numeric) return;
        if ([_value containsString:@"."]) return;
        if (_value.length == 0) _value = @"0";
    }

    NSUInteger limit = _numeric ? 5 : 15;
    if (_value.length >= limit) return;

    _value = [_value stringByAppendingString:t];
    _valueLabel.text = _value;
}

- (void)cancelTapped {
    if (self.onCancel) self.onCancel();
}

- (void)doneTapped {
    if (self.onDone) self.onDone(_value);
}

- (void)layoutSubviews {
    [super layoutSubviews];

    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;

    CGFloat cardW = MIN(320.0, w - 32.0);
    CGFloat cardH = 452.0;
    _card.frame = CGRectMake((w - cardW) / 2.0, (h - cardH) / 2.0, cardW, cardH);

    CGFloat cw = _card.bounds.size.width;

    _titleLabel.frame = CGRectMake(18, 14, cw - 36, 20);
    _valueLabel.frame = CGRectMake(18, 40, cw - 36, 50);

    CGFloat pad = 16.0;
    CGFloat gap = 8.0;
    CGFloat keyW = (cw - pad * 2.0 - gap * 2.0) / 3.0;
    CGFloat keyH = 52.0;
    CGFloat top = 104.0;

    for (NSUInteger i = 0; i < _keys.count; i++) {
        NSUInteger row = i / 3;
        NSUInteger col = i % 3;
        _keys[i].frame = CGRectMake(pad + col * (keyW + gap),
                                    top + row * (keyH + gap),
                                    keyW, keyH);
    }

    CGFloat btnY = top + 4 * (keyH + gap) + 6.0;
    CGFloat btnW = (cw - pad * 2.0 - gap) / 2.0;
    _cancelBtn.frame = CGRectMake(pad, btnY, btnW, 46.0);
    _doneBtn.frame = CGRectMake(pad + btnW + gap, btnY, btnW, 46.0);
}

@end

#pragma mark - настройки

@implementation PadSettingsView {
    UIView *_card;
    UILabel *_titleLabel;
    UILabel *_addrLabel;
    UILabel *_statusLabel;
    UIView *_dot;
    UIButton *_findBtn;
    UIButton *_manualBtn;
    UIButton *_closeBtn;

    NSString *_host;
    uint16_t _port;
    NSString *_pendingHost;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;

    self.backgroundColor = [UIColor colorWithWhite:0.0 alpha:0.55];

    _card = [[UIView alloc] initWithFrame:CGRectZero];
    _card.backgroundColor = [UIColor colorWithWhite:0.09 alpha:1.0];
    _card.layer.cornerRadius = 18.0;
    _card.layer.borderWidth = 1.0;
    _card.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.12].CGColor;
    [self addSubview:_card];

    _titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _titleLabel.text = @"PhonePad";
    _titleLabel.textColor = [UIColor whiteColor];
    _titleLabel.font = [UIFont boldSystemFontOfSize:21.0];
    [_card addSubview:_titleLabel];

    _dot = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 9, 9)];
    _dot.layer.cornerRadius = 4.5;
    _dot.backgroundColor = [UIColor colorWithRed:0.85 green:0.3 blue:0.3 alpha:1.0];
    [_card addSubview:_dot];

    _statusLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _statusLabel.text = @"нет связи";
    _statusLabel.textColor = [UIColor colorWithWhite:0.6 alpha:1.0];
    _statusLabel.font = [UIFont systemFontOfSize:13.0];
    [_card addSubview:_statusLabel];

    _addrLabel = [[UILabel alloc] initWithFrame:CGRectZero];
    _addrLabel.text = @"—";
    _addrLabel.textAlignment = NSTextAlignmentCenter;
    _addrLabel.textColor = [UIColor colorWithWhite:0.9 alpha:1.0];
    _addrLabel.font = [UIFont monospacedDigitSystemFontOfSize:19.0
                                                       weight:UIFontWeightMedium];
    _addrLabel.adjustsFontSizeToFitWidth = YES;
    _addrLabel.minimumScaleFactor = 0.6;
    _addrLabel.backgroundColor = [UIColor colorWithWhite:0.02 alpha:1.0];
    _addrLabel.layer.cornerRadius = 10.0;
    _addrLabel.layer.masksToBounds = YES;
    [_card addSubview:_addrLabel];

    _findBtn = [self makeButton:@"Найти ПК заново"
                          color:[UIColor colorWithRed:0.18 green:0.62 blue:0.38 alpha:1.0]
                         action:@selector(findTapped)];
    [_card addSubview:_findBtn];

    _manualBtn = [self makeButton:@"Ввести адрес вручную"
                            color:[UIColor colorWithWhite:0.18 alpha:1.0]
                           action:@selector(manualTapped)];
    [_card addSubview:_manualBtn];

    _closeBtn = [self makeButton:@"Закрыть"
                           color:[UIColor colorWithWhite:0.16 alpha:1.0]
                          action:@selector(closeTapped)];
    [_card addSubview:_closeBtn];

    UITapGestureRecognizer *tap =
        [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(backgroundTapped:)];
    [self addGestureRecognizer:tap];

    return self;
}

- (UIButton *)makeButton:(NSString *)title color:(UIColor *)color action:(SEL)action {
    UIButton *b = [UIButton buttonWithType:UIButtonTypeSystem];
    [b setTitle:title forState:UIControlStateNormal];
    [b setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    b.titleLabel.font = [UIFont systemFontOfSize:15.5];
    b.backgroundColor = color;
    b.layer.cornerRadius = 12.0;
    [b addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
    return b;
}

- (void)backgroundTapped:(UITapGestureRecognizer *)g {
    CGPoint p = [g locationInView:self];
    UIView *hit = [self hitTest:p withEvent:nil];
    if (hit && hit != self) return;      // попали в карточку, кнопку или клавиатуру
    if (self.onClose) self.onClose();
}

- (void)findTapped {
    if (self.onRediscover) self.onRediscover();
}

- (void)closeTapped {
    if (self.onClose) self.onClose();
}

- (void)manualTapped {
    __weak PadSettingsView *weakSelf = self;
    _pendingHost = nil;

    PadKeypadView *hostPad = [[PadKeypadView alloc] initWithTitle:@"Адрес ПК (например 192.168.1.42)"
                                                            value:_host ?: @""
                                                          numeric:NO];
    hostPad.frame = self.bounds;
    hostPad.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

    __weak PadKeypadView *weakPad = hostPad;
    hostPad.onCancel = ^{ [weakPad removeFromSuperview]; };
    hostPad.onDone = ^(NSString *value) {
        [weakPad removeFromSuperview];
        PadSettingsView *s = weakSelf;
        if (!s) return;
        s->_pendingHost = [value copy];
        [s askPort];
    };

    [self addSubview:hostPad];
}

- (void)askPort {
    __weak PadSettingsView *weakSelf = self;

    NSString *start = _port ? [NSString stringWithFormat:@"%u", (unsigned)_port] : @"8091";
    PadKeypadView *portPad = [[PadKeypadView alloc] initWithTitle:@"Порт (обычно 8091)"
                                                            value:start
                                                          numeric:YES];
    portPad.frame = self.bounds;
    portPad.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

    __weak PadKeypadView *weakPad = portPad;
    portPad.onCancel = ^{ [weakPad removeFromSuperview]; };
    portPad.onDone = ^(NSString *value) {
        [weakPad removeFromSuperview];
        PadSettingsView *s = weakSelf;
        if (!s) return;

        NSInteger p = [value integerValue];
        if (p <= 0 || p > 65535) p = 8091;

        NSString *host = s->_pendingHost.length ? s->_pendingHost : s->_host;
        if (s.onSave) s.onSave(host ?: @"", (uint16_t)p);
    };

    [self addSubview:portPad];
}

- (void)updateConnected:(BOOL)connected
                   host:(NSString *)host
                   port:(uint16_t)port
                 manual:(BOOL)manual {
    _host = [host copy];
    _port = port;

    _dot.backgroundColor = connected
        ? [UIColor colorWithRed:0.24 green:0.86 blue:0.52 alpha:1.0]
        : [UIColor colorWithRed:0.85 green:0.3 blue:0.3 alpha:1.0];

    _statusLabel.text = connected
        ? @"на связи"
        : (manual ? @"нет связи · адрес задан вручную" : @"нет связи · ищу ПК");

    _addrLabel.text = host.length
        ? [NSString stringWithFormat:@"%@ : %u", host, (unsigned)port]
        : @"—";
}

- (void)layoutSubviews {
    [super layoutSubviews];

    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;

    CGFloat cardW = MIN(320.0, w - 32.0);
    CGFloat cardH = 306.0;
    _card.frame = CGRectMake((w - cardW) / 2.0, (h - cardH) / 2.0, cardW, cardH);

    CGFloat cw = _card.bounds.size.width;

    _titleLabel.frame = CGRectMake(20, 18, cw - 40, 28);

    _dot.frame = CGRectMake(20, 62, 9, 9);
    _statusLabel.frame = CGRectMake(34, 55, cw - 54, 20);

    _addrLabel.frame = CGRectMake(20, 84, cw - 40, 46);

    CGFloat pad = 20.0;
    CGFloat btnW = cw - pad * 2.0;

    _findBtn.frame = CGRectMake(pad, 144, btnW, 44);
    _manualBtn.frame = CGRectMake(pad, 196, btnW, 44);
    _closeBtn.frame = CGRectMake(pad, 248, btnW, 40);
}

@end
