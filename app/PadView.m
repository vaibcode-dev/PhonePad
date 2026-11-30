#import "PadView.h"

#import <math.h>

static const CGFloat kTapPx = 14.0;
static const NSTimeInterval kTapTime = 0.40;
static const NSTimeInterval kLongTime = 0.55;
static const CGFloat kWheelStep = 12.0;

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

        // Аварийный выход: тап тремя пальцами закрывает тачпад.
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
