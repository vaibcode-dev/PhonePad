#import "AppDelegate.h"

#import <stdlib.h>

#import "LaunchViewController.h"
#import "PadClient.h"
#import "RootViewController.h"

// Твик ставится тем же .deb, поэтому его файл — самый надёжный признак,
// что оверлей доступен. Ping/pong нужен на случай, если твик не загрузился
// (Safe Mode, отключённые твики в Dopamine).
static NSString *const kTweakDylib =
    @"/var/jb/Library/MobileSubstrate/DynamicLibraries/PhonePad.dylib";

// Твик в SpringBoard отвечает на ping уведомлением pong.
static volatile BOOL gTweakAlive = NO;

static void PadPongCallback(CFNotificationCenterRef center, void *observer,
                            CFNotificationName name, const void *object,
                            CFDictionaryRef userInfo) {
    gTweakAlive = YES;
}

static void PadPost(NSString *name) {
    CFNotificationCenterRef darwin = CFNotificationCenterGetDarwinNotifyCenter();
    CFNotificationCenterPostNotification(darwin, (__bridge CFStringRef)name,
                                         NULL, NULL, TRUE);
}

@interface AppDelegate ()
- (void)askTweak:(NSInteger)tries;
@end

@implementation AppDelegate

- (BOOL)application:(UIApplication *)application
        didFinishLaunchingWithOptions:(NSDictionary *)launchOptions {
    self.window = [[UIWindow alloc] initWithFrame:[UIScreen mainScreen].bounds];
    self.window.backgroundColor = [UIColor blackColor];
    self.window.rootViewController = [[LaunchViewController alloc] init];
    [self.window makeKeyAndVisible];

    // Твика нет — не ждём и работаем как обычное приложение-тачпад.
    if (![[NSFileManager defaultManager] fileExistsAtPath:kTweakDylib]) {
        self.window.rootViewController = [[RootViewController alloc] init];
        return YES;
    }

    CFNotificationCenterRef darwin = CFNotificationCenterGetDarwinNotifyCenter();
    CFNotificationCenterAddObserver(darwin, NULL, PadPongCallback,
                                    CFSTR("com.vaibcode.phonepad.pong"),
                                    NULL,
                                    CFNotificationSuspensionBehaviorDeliverImmediately);

    // Спрашиваем твик, установлен ли он. Darwin-уведомления доставляются
    // синхронно, но после respring твик может грузиться на секунду позже —
    // поэтому несколько попыток.
    [self askTweak:3];

    return YES;
}

- (void)askTweak:(NSInteger)tries {
    PadPost(@"com.vaibcode.phonepad.ping");

    __weak AppDelegate *weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        AppDelegate *s = weakSelf;
        if (!s) return;

        if (gTweakAlive) {
            // Просим твик показать оверлей и уходим с дороги. Оверлей живёт
            // в сцене SpringBoard и переживёт закрытие этого приложения.
            PadPost(@"com.vaibcode.phonepad.open");

            dispatch_after(dispatch_time(DISPATCH_TIME_NOW,
                                         (int64_t)(0.15 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{
                exit(0);
            });
            return;
        }

        if (tries > 1) {
            [s askTweak:tries - 1];
            return;
        }

        // Твик установлен, но не загрузился — показываем тачпад сами.
        s.window.rootViewController = [[RootViewController alloc] init];
    });
}

- (void)applicationDidEnterBackground:(UIApplication *)application {
    // приложение свернули — отпускаем зажатые кнопки и закрываем сокет
    [[PadClient shared] stop];
}

- (void)applicationWillEnterForeground:(UIApplication *)application {
    [[PadClient shared] start];
}

- (void)applicationWillTerminate:(UIApplication *)application {
    [[PadClient shared] stop];
}

@end
