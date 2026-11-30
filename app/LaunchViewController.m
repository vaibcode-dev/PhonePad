#import "LaunchViewController.h"

@implementation LaunchViewController {
    UIImageView *_icon;
    UILabel *_title;
    UILabel *_subtitle;
    UIActivityIndicatorView *_spinner;
}

- (void)viewDidLoad {
    [super viewDidLoad];

    self.view.backgroundColor =
        [UIColor colorWithRed:0.043 green:0.047 blue:0.063 alpha:1.0];

    UIImage *img = [UIImage imageNamed:@"AppIcon60x60"];
    if (!img) img = [UIImage imageNamed:@"AppIcon1024"];

    _icon = [[UIImageView alloc] initWithImage:img];
    _icon.contentMode = UIViewContentModeScaleAspectFit;
    _icon.layer.cornerRadius = 16.0;
    _icon.layer.masksToBounds = YES;
    [self.view addSubview:_icon];

    _title = [[UILabel alloc] initWithFrame:CGRectZero];
    _title.text = @"PhonePad";
    _title.textColor = [UIColor colorWithWhite:0.96 alpha:1.0];
    _title.font = [UIFont boldSystemFontOfSize:26.0];
    _title.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:_title];

    _subtitle = [[UILabel alloc] initWithFrame:CGRectZero];
    _subtitle.text = @"открываю тачпад…";
    _subtitle.textColor = [UIColor colorWithWhite:0.55 alpha:1.0];
    _subtitle.font = [UIFont systemFontOfSize:13.5];
    _subtitle.textAlignment = NSTextAlignmentCenter;
    [self.view addSubview:_subtitle];

    _spinner = [[UIActivityIndicatorView alloc]
        initWithActivityIndicatorStyle:UIActivityIndicatorViewStyleMedium];
    _spinner.color = [UIColor colorWithWhite:0.6 alpha:1.0];
    [self.view addSubview:_spinner];
    [_spinner startAnimating];
}

- (void)viewDidLayoutSubviews {
    [super viewDidLayoutSubviews];

    CGFloat w = self.view.bounds.size.width;
    CGFloat h = self.view.bounds.size.height;
    CGFloat cx = w / 2.0;
    CGFloat cy = h / 2.0 - 40.0;

    _icon.frame = CGRectMake(cx - 38, cy - 92, 76, 76);
    _title.frame = CGRectMake(0, cy - 4, w, 32);
    _subtitle.frame = CGRectMake(0, cy + 34, w, 20);
    _spinner.frame = CGRectMake(cx - 10, cy + 66, 20, 20);
}

@end
