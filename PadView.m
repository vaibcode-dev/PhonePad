#import "PadView.h"

#import <math.h>

static const CGFloat kTapPx = 14.0;
static const NSTimeInterval kTapTime = 0.40;
static const NSTimeInterval kLongTime = 0.55;
static const CGFloat kWheelStep = 12.0;

#pragma mark - PadView

@implementation PadView {
    UITouch *_t1;
    UITouch *_t2;

    CGPoint _start;
    CGPoint _last;
    NSTimeInterval _startTime;
    NSTimeInterval _twoStart;

    BOOL _moved;
    BOOL _twoTapOK;
    NSInteger _mode;            // 0 нет, 1 палец, 2 прокрутка, 3 перетаскивание

    NSInteger _longGen;
    CGFloat _fracX;
    CGFloat _fracY;
    CGFloat _accX;
    CGFloat _accY;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor clearColor];
        self.multipleTouchEnabled = YES;
        self.exclusiveTouch = NO;
        self.sensitivity = 1.8;

        // Аварийный выход: тап тремя пальцами закрывает тачпад, даже если
        // шапка почему-то недоступна.
        UITapGestureRecognizer *closeTap =
            [[UITapGestureRecognizer alloc] initWithTarget:self
                                                    action:@selector(handleCloseTap:)];
        closeTap.numberOfTouchesRequired = 3;
        closeTap.cancelsTouchesInView = NO;
        closeTap.delaysTouchesEnded = NO;
        [self addGestureRecognizer:closeTap];
    }
    return self;
}

- (void)handleCloseTap:(UITapGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateEnded) return;
    if (self.onCloseRequest) self.onCloseRequest();
}

- (void)reset {
    _longGen++;
    if (_mode == 3) {
        [self.client sendEvent:@{ @"t": @"u", @"b": @"left" }];
    }
    _mode = 0;
    _t1 = nil;
    _t2 = nil;
    _moved = NO;
}

#pragma mark касания

- (void)touchesBegan:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (self.onActivity) self.onActivity();

    for (UITouch *t in touches) {
        if (_mode == 0) {
            _t1 = t;
            _start = [t locationInView:self];
            _last = _start;
            _startTime = t.timestamp;
            _moved = NO;
            _mode = 1;
            _fracX = 0;
            _fracY = 0;
            [self armLongPress];
        } else if (_mode == 1 && !_t2) {
            _t2 = t;
            _twoTapOK = !_moved;
            _twoStart = t.timestamp;
            _last = [self centroid];
            _accX = 0;
            _accY = 0;
            _mode = 2;
            _longGen++;
        }
    }
}

- (void)touchesMoved:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if ((_mode == 1 || _mode == 3) && _t1) {
        CGPoint p = [_t1 locationInView:self];
        CGFloat dx = p.x - _last.x;
        CGFloat dy = p.y - _last.y;
        _last = p;

        if (hypot(p.x - _start.x, p.y - _start.y) > kTapPx) _moved = YES;
        [self moveBy:dx dy:dy];
        return;
    }

    if (_mode == 2 && _t1 && _t2) {
        CGPoint c = [self centroid];
        CGFloat dx = c.x - _last.x;
        CGFloat dy = c.y - _last.y;
        _last = c;

        if (fabs(dx) > 2.0 || fabs(dy) > 2.0) _twoTapOK = NO;
        [self scrollBy:dx dy:dy];
    }
}

- (void)touchesEnded:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    for (UITouch *t in touches) {
        if (_mode == 3) {
            if (t == _t1) {
                [self.client sendEvent:@{ @"t": @"u", @"b": @"left" }];
                [self finish];
            }
            continue;
        }

        if (_mode == 2) {
            BOOL quick = (t.timestamp - _twoStart) < kTapTime;
            if (_twoTapOK && quick) {
                [self.client sendEvent:@{ @"t": @"c", @"b": @"right" }];
            }
            [self finish];
            continue;
        }

        if (_mode == 1 && t == _t1) {
            BOOL quick = (t.timestamp - _startTime) < kTapTime;
            if (!_moved && quick) {
                [self.client sendEvent:@{ @"t": @"c", @"b": @"left" }];
            }
            [self finish];
        }
    }
}

- (void)touchesCancelled:(NSSet<UITouch *> *)touches withEvent:(UIEvent *)event {
    if (_mode == 3) {
        [self.client sendEvent:@{ @"t": @"u", @"b": @"left" }];
    }
    [self finish];
}

#pragma mark внутреннее

- (void)finish {
    _longGen++;
    _mode = 0;
    _t1 = nil;
    _t2 = nil;
    _moved = NO;
}

- (CGPoint)centroid {
    CGPoint a = [_t1 locationInView:self];
    if (!_t2) return a;
    CGPoint b = [_t2 locationInView:self];
    return CGPointMake((a.x + b.x) * 0.5, (a.y + b.y) * 0.5);
}

- (void)armLongPress {
    NSInteger gen = ++_longGen;
    __weak PadView *weakSelf = self;

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(kLongTime * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        PadView *s = weakSelf;
        if (!s) return;
        if (gen != s->_longGen || s->_mode != 1 || s->_moved) return;

        s->_mode = 3;
        [s.client sendEvent:@{ @"t": @"d", @"b": @"left" }];

        UIImpactFeedbackGenerator *haptic =
            [[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium];
        [haptic impactOccurred];
    });
}

- (void)moveBy:(CGFloat)dx dy:(CGFloat)dy {
    CGFloat sens = self.sensitivity > 0 ? self.sensitivity : 1.8;
    CGFloat dist = hypot(dx, dy);
    CGFloat speed = 1.0 + MIN(dist, 30.0) * 0.02;    // лёгкое ускорение

    _fracX += dx * sens * speed;
    _fracY += dy * sens * speed;

    NSInteger ix = (NSInteger)_fracX;
    NSInteger iy = (NSInteger)_fracY;
    if (!ix && !iy) return;

    _fracX -= ix;
    _fracY -= iy;

    [self.client sendEvent:@{ @"t": @"m", @"dx": @(ix), @"dy": @(iy) }];
}

- (void)scrollBy:(CGFloat)dx dy:(CGFloat)dy {
    _accX += dx;
    _accY += dy;

    NSInteger sx = 0;
    NSInteger sy = 0;

    while (_accY >= kWheelStep)  { _accY -= kWheelStep; sy++; }
    while (_accY <= -kWheelStep) { _accY += kWheelStep; sy--; }
    while (_accX >= kWheelStep)  { _accX -= kWheelStep; sx++; }
    while (_accX <= -kWheelStep) { _accX += kWheelStep; sx--; }

    sx = MAX(-10, MIN(10, sx));
    sy = MAX(-10, MIN(10, sy));

    if (sy) [self.client sendEvent:@{ @"t": @"w", @"dy": @(sy) }];
    if (sx) [self.client sendEvent:@{ @"t": @"h", @"dx": @(sx) }];
}

@end

#pragma mark - PadButton

@implementation PadButton {
    CGPoint _grabOffset;
    BOOL _dragged;
    CGFloat _size;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        _size = frame.size.width;

        self.backgroundColor = [UIColor colorWithWhite:0.06 alpha:0.82];
        self.layer.cornerRadius = _size / 2.0;
        self.layer.borderWidth = 1.5;
        self.layer.borderColor = [UIColor colorWithWhite:1.0 alpha:0.22].CGColor;
        self.layer.shadowColor = [UIColor blackColor].CGColor;
        self.layer.shadowOpacity = 0.35;
        self.layer.shadowRadius = 6.0;
        self.layer.shadowOffset = CGSizeMake(0, 2);

        UIImageView *icon = nil;
        UIImage *img = [UIImage systemImageNamed:@"hand.point.up.left.fill"];
        if (img) {
            icon = [[UIImageView alloc] initWithImage:img];
            icon.tintColor = [UIColor colorWithWhite:0.95 alpha:1.0];
            icon.contentMode = UIViewContentModeScaleAspectFit;
            icon.frame = CGRectMake(_size * 0.26, _size * 0.26,
                                    _size * 0.48, _size * 0.48);
            icon.userInteractionEnabled = NO;
            [self addSubview:icon];
        } else {
            UILabel *label = [[UILabel alloc] initWithFrame:self.bounds];
            label.text = @"TP";
            label.textAlignment = NSTextAlignmentCenter;
            label.textColor = [UIColor whiteColor];
            label.font = [UIFont boldSystemFontOfSize:_size * 0.3];
            label.userInteractionEnabled = NO;
            [self addSubview:label];
        }

        UIPanGestureRecognizer *pan =
            [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
        UILongPressGestureRecognizer *longPress =
            [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleLong:)];
        longPress.minimumPressDuration = 0.6;
        UITapGestureRecognizer *tap =
            [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap:)];
        [tap requireGestureRecognizerToFail:longPress];

        [self addGestureRecognizer:pan];
        [self addGestureRecognizer:longPress];
        [self addGestureRecognizer:tap];
    }
    return self;
}

- (void)handleTap:(UITapGestureRecognizer *)g {
    if (g.state == UIGestureRecognizerStateEnded && self.onTap) self.onTap();
}

- (void)handleLong:(UILongPressGestureRecognizer *)g {
    if (g.state == UIGestureRecognizerStateBegan && self.onLongPress) self.onLongPress();
}

- (void)handlePan:(UIPanGestureRecognizer *)g {
    UIView *parent = self.superview;
    if (!parent) return;

    if (g.state == UIGestureRecognizerStateBegan) {
        _dragged = NO;
        _grabOffset = [g locationInView:self];
    }

    if (g.state == UIGestureRecognizerStateBegan ||
        g.state == UIGestureRecognizerStateChanged) {
        CGPoint p = [g locationInView:parent];
        CGPoint c = CGPointMake(p.x - _grabOffset.x + _size / 2.0,
                                p.y - _grabOffset.y + _size / 2.0);
        [self clampCenter:&c inBounds:parent.bounds];
        self.center = c;

        CGPoint tr = [g translationInView:parent];
        if (hypot(tr.x, tr.y) > 6.0) _dragged = YES;
        return;
    }

    if (g.state == UIGestureRecognizerStateEnded ||
        g.state == UIGestureRecognizerStateCancelled) {
        [self snapToEdgeInBounds:parent.bounds];
        if (_dragged && self.onMoved) self.onMoved(self.center);
    }
}

- (void)clampCenter:(CGPoint *)c inBounds:(CGRect)bounds {
    CGFloat margin = 8.0 + _size / 2.0;
    c->x = MAX(margin, MIN(bounds.size.width - margin, c->x));
    c->y = MAX(margin + 30.0, MIN(bounds.size.height - margin - 20.0, c->y));
}

- (void)snapToEdgeInBounds:(CGRect)bounds {
    CGFloat margin = 8.0 + _size / 2.0;
    CGFloat x = (self.center.x < bounds.size.width / 2.0)
                    ? margin
                    : bounds.size.width - margin;
    CGPoint target = CGPointMake(x, self.center.y);
    [self clampCenter:&target inBounds:bounds];

    [UIView animateWithDuration:0.2
                          delay:0
                        options:UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
                         self.center = target;
                     }
                     completion:nil];
}

- (void)placeAtFraction:(CGPoint)fraction inBounds:(CGRect)bounds animated:(BOOL)animated {
    CGFloat margin = 8.0 + _size / 2.0;
    CGFloat x = margin + fraction.x * (bounds.size.width - margin * 2.0);
    CGFloat y = margin + fraction.y * (bounds.size.height - margin * 2.0);
    CGPoint target = CGPointMake(x, y);
    [self clampCenter:&target inBounds:bounds];

    if (animated) {
        [UIView animateWithDuration:0.2 animations:^{ self.center = target; }];
    } else {
        self.center = target;
    }
}

@end

#pragma mark - PadPanelView

@implementation PadPanelView {
    UIView *_topBar;
    UILabel *_title;
    UIView *_dot;
    UILabel *_status;
    UIButton *_gear;
    UIButton *_close;
    UILabel *_hint;
}

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.backgroundColor = [UIColor colorWithWhite:0.02 alpha:0.97];

        _topBar = [[UIView alloc] initWithFrame:CGRectZero];
        _topBar.backgroundColor = [UIColor colorWithWhite:0.08 alpha:1.0];
        [self addSubview:_topBar];

        _title = [[UILabel alloc] initWithFrame:CGRectZero];
        _title.text = @"PhonePad";
        _title.textColor = [UIColor colorWithWhite:0.95 alpha:1.0];
        _title.font = [UIFont boldSystemFontOfSize:17.0];
        [_topBar addSubview:_title];

        _dot = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 9, 9)];
        _dot.layer.cornerRadius = 4.5;
        _dot.backgroundColor = [UIColor colorWithRed:0.85 green:0.3 blue:0.3 alpha:1.0];
        [_topBar addSubview:_dot];

        _status = [[UILabel alloc] initWithFrame:CGRectZero];
        _status.text = @"нет связи";
        _status.textColor = [UIColor colorWithWhite:0.62 alpha:1.0];
        _status.font = [UIFont systemFontOfSize:12.5];
        [_topBar addSubview:_status];

        _gear = [UIButton buttonWithType:UIButtonTypeSystem];
        [_gear setTitle:@"Настройки" forState:UIControlStateNormal];
        [_gear setTitleColor:[UIColor colorWithWhite:0.85 alpha:1.0] forState:UIControlStateNormal];
        _gear.titleLabel.font = [UIFont systemFontOfSize:13.5];
        _gear.backgroundColor = [UIColor colorWithWhite:0.16 alpha:1.0];
        _gear.layer.cornerRadius = 14.0;
        [_gear addTarget:self action:@selector(settingsTapped)
        forControlEvents:UIControlEventTouchUpInside];
        [_topBar addSubview:_gear];

        _close = [UIButton buttonWithType:UIButtonTypeSystem];
        [_close setTitle:@"Закрыть" forState:UIControlStateNormal];
        [_close setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
        _close.titleLabel.font = [UIFont boldSystemFontOfSize:13.5];
        _close.backgroundColor = [UIColor colorWithRed:0.85 green:0.25 blue:0.25 alpha:1.0];
        _close.layer.cornerRadius = 14.0;
        [_close addTarget:self action:@selector(closeTapped)
         forControlEvents:UIControlEventTouchUpInside];
        [_topBar addSubview:_close];

        _pad = [[PadView alloc] initWithFrame:CGRectZero];
        [self addSubview:_pad];

        _hint = [[UILabel alloc] initWithFrame:CGRectZero];
        _hint.numberOfLines = 0;
        _hint.textAlignment = NSTextAlignmentCenter;
        _hint.textColor = [UIColor colorWithWhite:0.55 alpha:1.0];
        _hint.font = [UIFont systemFontOfSize:12.5];
        _hint.text = @"води пальцем — курсор\nтап — клик · два пальца — прокрутка\n"
                     @"два пальца тап — правый клик\nдержи 0,5 с — перетаскивание\n"
                     @"3 пальца — закрыть тачпад";
        _hint.userInteractionEnabled = NO;
        [self addSubview:_hint];

        __weak PadPanelView *weakSelf = self;
        _pad.onActivity = ^{
            PadPanelView *s = weakSelf;
            if (!s) return;
            [UIView animateWithDuration:0.35 animations:^{
                s->_hint.alpha = 0.0;
            }];
        };
    }
    return self;
}

- (void)settingsTapped {
    if (self.onSettings) self.onSettings();
}

- (void)closeTapped {
    if (self.onClose) self.onClose();
}

- (void)setConnected:(BOOL)connected {
    _dot.backgroundColor = connected
        ? [UIColor colorWithRed:0.24 green:0.86 blue:0.52 alpha:1.0]
        : [UIColor colorWithRed:0.85 green:0.3 blue:0.3 alpha:1.0];
    _status.text = connected ? @"на связи" : @"нет связи";
}

- (void)layoutSubviews {
    [super layoutSubviews];

    CGFloat w = self.bounds.size.width;
    CGFloat h = self.bounds.size.height;
    CGFloat safeTop = self.safeAreaInsets.top;
    CGFloat safeBottom = self.safeAreaInsets.bottom;

    CGFloat barH = 50.0;
    _topBar.frame = CGRectMake(0, 0, w, safeTop + barH);

    CGFloat midY = safeTop + barH / 2.0;

    _title.frame = CGRectMake(16, safeTop + 7, 120, 22);

    CGSize gearSize = CGSizeMake(92, 30);
    _gear.frame = CGRectMake(w - 16 - gearSize.width, midY - gearSize.height / 2.0,
                             gearSize.width, gearSize.height);

    CGSize closeSize = CGSizeMake(76, 30);
    _close.frame = CGRectMake(_gear.frame.origin.x - 8 - closeSize.width,
                              midY - closeSize.height / 2.0,
                              closeSize.width, closeSize.height);

    _dot.frame = CGRectMake(18, safeTop + 34, 8, 8);
    _status.frame = CGRectMake(30, safeTop + 27, 130, 16);

    CGFloat padTop = safeTop + barH;
    _pad.frame = CGRectMake(0, padTop, w, h - padTop);

    CGFloat hintH = 94.0;
    _hint.frame = CGRectMake(16, h - safeBottom - hintH - 8, w - 32, hintH);
}

@end
