#import "PadClient.h"

#import <sys/socket.h>
#import <sys/select.h>
#import <sys/time.h>
#import <netinet/in.h>
#import <netinet/tcp.h>
#import <arpa/inet.h>
#import <unistd.h>
#import <fcntl.h>
#import <errno.h>
#import <string.h>

static NSString *const kHostKey = @"PhonePadHost";
static NSString *const kPortKey = @"PhonePadPort";
static NSString *const kLastKey = @"PhonePadLastHost";

static NSString *const kDefaultHost = @"192.168.1.42";
static const uint16_t kDefaultPort = 8091;

@implementation PadClient {
    dispatch_queue_t _q;
    int _sock;
    BOOL _wanted;
    BOOL _connecting;
    BOOL _connected;
    BOOL _retryPending;
    dispatch_source_t _readSrc;

    NSArray *_cache;
    NSTimeInterval _cacheTime;
}

+ (instancetype)shared {
    static PadClient *client = nil;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        client = [[PadClient alloc] init];
    });
    return client;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _q = dispatch_queue_create("com.vaibcode.phonepadapp.client",
                                   DISPATCH_QUEUE_SERIAL);
        _sock = -1;
    }
    return self;
}

#pragma mark - настройки

- (NSUserDefaults *)defaults {
    return [NSUserDefaults standardUserDefaults];
}

- (NSString *)host {
    NSString *h = [[self defaults] stringForKey:kHostKey];
    if (h.length) return h;

    h = [[self defaults] stringForKey:kLastKey];
    if (h.length) return h;

    return kDefaultHost;
}

- (uint16_t)port {
    NSInteger p = [[self defaults] integerForKey:kPortKey];
    if (p <= 0 || p > 65535) return kDefaultPort;
    return (uint16_t)p;
}

- (BOOL)hasManualHost {
    return [[self defaults] stringForKey:kHostKey].length > 0;
}

- (void)setHost:(NSString *)host port:(uint16_t)port {
    NSUserDefaults *d = [self defaults];
    if (host.length) {
        [d setObject:host forKey:kHostKey];
        [d setObject:host forKey:kLastKey];
    } else {
        [d removeObjectForKey:kHostKey];
    }
    if (port > 0) [d setInteger:port forKey:kPortKey];
    [d synchronize];
    [self reconnect];
}

- (void)clearHost {
    NSUserDefaults *d = [self defaults];
    [d removeObjectForKey:kHostKey];
    [d synchronize];
    [self reconnect];
}

- (BOOL)isConnected {
    return _connected;
}

#pragma mark - жизненный цикл

- (void)start {
    [self reconnect];
}

- (void)stop {
    dispatch_async(_q, ^{
        self->_wanted = NO;
        [self dropSocket];
    });
}

- (void)reconnect {
    dispatch_async(_q, ^{
        self->_wanted = YES;
        self->_cache = nil;
        self->_cacheTime = 0;
        if (self->_sock >= 0) {
            [self dropSocket];
        } else {
            [self connectIfNeeded];
        }
    });
}

- (void)notify:(BOOL)connected {
    _connected = connected;
    PadStatusBlock block = self.statusBlock;
    if (block) block(connected);
}

#pragma mark - поиск ПК

- (NSArray *)discover {
    NSTimeInterval now = [NSDate timeIntervalSinceReferenceDate];
    if (_cache && now - _cacheTime < 8.0) return _cache;

    int fd = socket(AF_INET, SOCK_DGRAM, 0);
    if (fd < 0) return @[];

    int one = 1;
    setsockopt(fd, SOL_SOCKET, SO_BROADCAST, &one, sizeof(one));
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof(one));

    struct sockaddr_in dst;
    memset(&dst, 0, sizeof(dst));
    dst.sin_family = AF_INET;
    dst.sin_port = htons(self.port);
    dst.sin_addr.s_addr = htonl(INADDR_BROADCAST);

    const char *msg = "PHONEPAD?";
    sendto(fd, msg, strlen(msg), 0, (struct sockaddr *)&dst, sizeof(dst));

    NSMutableArray *ips = [NSMutableArray array];
    char buf[1024];

    for (int i = 0; i < 4; i++) {
        struct timeval tv;
        tv.tv_sec = 0;
        tv.tv_usec = (i == 0) ? 900000 : 250000;
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, sizeof(tv));

        struct sockaddr_in from;
        socklen_t flen = sizeof(from);
        ssize_t n = recvfrom(fd, buf, sizeof(buf) - 1, 0,
                             (struct sockaddr *)&from, &flen);
        if (n <= 0) break;
        buf[n] = 0;

        NSData *data = [NSData dataWithBytes:buf length:(NSUInteger)n];
        id obj = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
        if (![obj isKindOfClass:[NSDictionary class]]) continue;

        id list = [(NSDictionary *)obj objectForKey:@"ips"];
        if (![list isKindOfClass:[NSArray class]]) continue;

        for (id ip in (NSArray *)list) {
            if (![ip isKindOfClass:[NSString class]]) continue;
            if ([ips containsObject:ip]) continue;
            [ips addObject:ip];
        }
    }

    close(fd);

    _cache = ips.count ? [ips copy] : @[];
    _cacheTime = now;
    return _cache;
}

#pragma mark - соединение

- (NSArray *)targets {
    if ([self hasManualHost]) return @[self.host];

    NSArray *found = [self discover];
    if (found.count) return found;

    NSString *last = [[self defaults] stringForKey:kLastKey];
    if (last.length) return @[last];

    return @[kDefaultHost];
}

- (void)connectIfNeeded {
    if (!_wanted || _sock >= 0 || _connecting) return;
    _connecting = YES;

    BOOL ok = NO;
    for (NSString *ip in [self targets]) {
        if (!_wanted) break;
        if ([self openTo:ip]) {
            ok = YES;
            break;
        }
    }

    _connecting = NO;

    if (ok) {
        [self startRead];
        [self notify:YES];
    } else {
        [self scheduleRetry];
    }
}

- (BOOL)openTo:(NSString *)ip {
    struct sockaddr_in addr;
    memset(&addr, 0, sizeof(addr));
    addr.sin_family = AF_INET;
    addr.sin_port = htons(self.port);

    if (inet_pton(AF_INET, ip.UTF8String, &addr.sin_addr) != 1) return NO;

    int fd = socket(AF_INET, SOCK_STREAM, 0);
    if (fd < 0) return NO;

    int one = 1;
    setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &one, sizeof(one));

    int flags = fcntl(fd, F_GETFL, 0);
    fcntl(fd, F_SETFL, flags | O_NONBLOCK);

    int r = connect(fd, (struct sockaddr *)&addr, sizeof(addr));
    if (r < 0 && errno != EINPROGRESS) {
        close(fd);
        return NO;
    }

    if (r < 0) {
        fd_set wf;
        FD_ZERO(&wf);
        FD_SET(fd, &wf);
        struct timeval tv;
        tv.tv_sec = 2;
        tv.tv_usec = 0;

        r = select(fd + 1, NULL, &wf, NULL, &tv);
        if (r <= 0) {
            close(fd);
            return NO;
        }

        int err = 0;
        socklen_t elen = sizeof(err);
        getsockopt(fd, SOL_SOCKET, SO_ERROR, &err, &elen);
        if (err) {
            close(fd);
            return NO;
        }
    }

    setsockopt(fd, IPPROTO_TCP, TCP_NODELAY, &one, sizeof(one));

    _sock = fd;

    NSUserDefaults *d = [self defaults];
    [d setObject:ip forKey:kLastKey];
    [d synchronize];

    return YES;
}

- (void)startRead {
    int fd = _sock;
    if (fd < 0) return;

    dispatch_source_t src = dispatch_source_create(DISPATCH_SOURCE_TYPE_READ,
                                                   (uintptr_t)fd, 0, _q);
    if (!src) return;

    __weak PadClient *weakSelf = self;
    dispatch_source_set_event_handler(src, ^{
        PadClient *strongSelf = weakSelf;
        if (!strongSelf) return;

        char buf[512];
        ssize_t n = recv(fd, buf, sizeof(buf), 0);
        if (n <= 0) {
            [strongSelf dropSocket];
        }
    });

    _readSrc = src;
    dispatch_resume(src);
}

- (void)dropSocket {
    if (_sock < 0) return;

    int fd = _sock;
    _sock = -1;

    dispatch_source_t src = _readSrc;
    _readSrc = nil;

    __weak PadClient *weakSelf = self;
    if (src) {
        dispatch_source_set_cancel_handler(src, ^{
            close(fd);
            [weakSelf connectIfNeeded];
        });
        dispatch_source_cancel(src);
    } else {
        close(fd);
        [self connectIfNeeded];
    }

    [self notify:NO];
}

- (void)scheduleRetry {
    if (!_wanted || _retryPending) return;
    _retryPending = YES;

    __weak PadClient *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)),
                   _q, ^{
        PadClient *strongSelf = weakSelf;
        if (!strongSelf) return;
        strongSelf->_retryPending = NO;
        [strongSelf connectIfNeeded];
    });
}

#pragma mark - отправка

- (void)sendEvent:(NSDictionary *)event {
    if (!event) return;

    NSData *json = [NSJSONSerialization dataWithJSONObject:event
                                                   options:0
                                                     error:NULL];
    if (!json) return;

    NSMutableData *line = [json mutableCopy];
    [line appendBytes:"\n" length:1];

    dispatch_async(_q, ^{
        int fd = self->_sock;
        if (fd < 0) return;

        const uint8_t *p = (const uint8_t *)line.bytes;
        NSUInteger left = line.length;

        while (left > 0) {
            ssize_t n = send(fd, p, left, 0);
            if (n > 0) {
                p += n;
                left -= (NSUInteger)n;
                continue;
            }
            if (n < 0 && (errno == EAGAIN || errno == EWOULDBLOCK)) {
                return;                     // перегрузка — событие теряем
            }
            [self dropSocket];
            return;
        }
    });
}

@end
