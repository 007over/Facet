// SPDX-License-Identifier: GPL-3.0-only
//
//  main.m
//  CardFaceProbe —— 先验证 hotd0g 的 fid 路由能不能读写 /private/var/mobile/Library。
//  只读优先；写测试是「建一个临时文件再删」和「O_RDWR 打开卡面文件但不写」。
//

#import <UIKit/UIKit.h>
#import "H0Access.h"

#include <dirent.h>
#include <errno.h>
#include <string.h>
#include <sys/stat.h>

static NSMutableString *gReport;
static UITextView *gTextView;

static void Flush(void);

static void LOG(NSString *format, ...) NS_FORMAT_FUNCTION(1, 2);
static void LOG(NSString *format, ...) {
    va_list args;
    va_start(args, format);
    NSString *line = [[NSString alloc] initWithFormat:format arguments:args];
    va_end(args);
    if (!gReport) gReport = [NSMutableString string];
    [gReport appendFormat:@"%@\n", line];
    NSLog(@"[probe] %@", line);
    dispatch_async(dispatch_get_main_queue(), ^{ Flush(); });
}

static void Flush(void) {
    if (!gTextView) return;
    gTextView.text = gReport ?: @"";
    if (gTextView.text.length > 0) {
        [gTextView scrollRangeToVisible:NSMakeRange(gTextView.text.length - 1, 1)];
    }
}

static NSString *ListDir(NSString *path, int *errOut) {
    if (errOut) *errOut = 0;
    DIR *dir = opendir(path.fileSystemRepresentation);
    if (!dir) {
        if (errOut) *errOut = errno;
        return nil;
    }
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    struct dirent *entry;
    while ((entry = readdir(dir))) {
        if (!strcmp(entry->d_name, ".") || !strcmp(entry->d_name, "..")) continue;
        [names addObject:@(entry->d_name)];
        if (names.count >= 400) break;
    }
    closedir(dir);
    NSArray *sample = [names subarrayWithRange:NSMakeRange(0, MIN((NSUInteger)8, names.count))];
    return [NSString stringWithFormat:@"%lu entries: %@", (unsigned long)names.count,
            sample.count ? [sample componentsJoinedByString:@" | "] : @"(empty)"];
}

static void TestDirectoryWrite(NSString *dir, NSString *tag) {
    if (!dir.length) return;
    NSString *name = [NSString stringWithFormat:@".cardface-probe-%@.txt", tag];
    NSString *path = [dir stringByAppendingPathComponent:name];
    NSData *payload = [@"cardface-probe write test" dataUsingEncoding:NSUTF8StringEncoding];

    errno = 0;
    BOOL wrote = [payload writeToFile:path atomically:NO];
    int writeErrno = wrote ? 0 : errno;
    LOG(@"  write-file %@ → %d errno=%d%s%@", [path lastPathComponent], wrote, writeErrno,
        writeErrno ? " " : "", writeErrno ? @(strerror(writeErrno)) : @"");

    errno = 0;
    NSData *back = [NSData dataWithContentsOfFile:path];
    LOG(@"  readback %lu bytes match=%d", (unsigned long)back.length,
        wrote && [back isEqualToData:payload]);

    BOOL removed = [[NSFileManager defaultManager] removeItemAtPath:path error:NULL];
    LOG(@"  cleanup → %d", removed);
}

static BOOL TestOpenReadWrite(NSString *file) {
    if (!file.length) return NO;
    errno = 0;
    int fd = open(file.fileSystemRepresentation, O_RDWR | O_CLOEXEC);
    int openErrno = fd >= 0 ? 0 : errno;
    LOG(@"  O_RDWR %@ → %d errno=%d%s%@", [file lastPathComponent], fd, openErrno,
        openErrno ? " " : "", openErrno ? @(strerror(openErrno)) : @"");
    if (fd >= 0) {
        close(fd);
        return YES;
    }
    return NO;
}

#pragma mark - 界面

@interface ProbeViewController : UIViewController
@end

@implementation ProbeViewController

- (void)viewDidLoad {
    [super viewDidLoad];
    self.view.backgroundColor = [UIColor blackColor];

    UILabel *title = [[UILabel alloc] initWithFrame:CGRectMake(16, 60, 360, 30)];
    title.text = @"CardFaceProbe · hotd0g fid";
    title.textColor = [UIColor colorWithRed:0.18 green:0.83 blue:0.66 alpha:1];
    title.font = [UIFont fontWithName:@"Menlo-Bold" size:15] ?: [UIFont boldSystemFontOfSize:15];
    [self.view addSubview:title];

    gTextView = [[UITextView alloc] initWithFrame:CGRectMake(12, 96, 366,
                                                             UIScreen.mainScreen.bounds.size.height - 140)];
    gTextView.backgroundColor = [UIColor colorWithWhite:0.06 alpha:1];
    gTextView.textColor = [UIColor colorWithWhite:0.85 alpha:1];
    gTextView.font = [UIFont fontWithName:@"Menlo" size:9.5] ?: [UIFont systemFontOfSize:9.5];
    gTextView.editable = NO;
    gTextView.text = @"启动中…\n";
    [self.view addSubview:gTextView];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.8 * NSEC_PER_SEC)),
                   dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        [self runProbe];
    });
}

- (void)runProbe {
    const char *writeEnv = getenv("PROBE_WRITE");
    const char *cleanEnv = getenv("PROBE_CLEAN");
    BOOL writeMode = writeEnv && *writeEnv;
    BOOL cleanMode = cleanEnv && *cleanEnv;
    LOG(@"==== prefs probe (write=%d clean=%d) ====", writeMode, cleanMode);
    LOG(@"system=%@ uid=%d", [[UIDevice currentDevice] systemVersion], getuid());

    NSString *library = @"/private/var/mobile/Library";
    NSString *resolved = nil, *method = nil;
    int64_t h = H0LeasePath(library, &resolved, &method);
    LOG(@"lease Library = %lld (%@)", h, method);

    NSArray *files = @[
        @"/private/var/mobile/Library/Preferences/com.apple.springboard.plist",
        @"/private/var/mobile/Library/Preferences/.GlobalPreferences.plist",
        @"/private/var/mobile/Library/CallServices/Greetings/default/StartDisclosureWithTone.m4a",
        @"/private/var/mobile/Library/CallServices/Greetings/default/StopDisclosure.caf",
        @"/private/var/mobile/Library/SpringBoard/IconState.plist",
    ];
    for (NSString *path in files) {
        struct stat st;
        errno = 0;
        int r = lstat(path.fileSystemRepresentation, &st);
        if (r != 0) { LOG(@"%@: lstat errno=%d %s", path, errno, strerror(errno)); continue; }
        errno = 0; int rd = open(path.fileSystemRepresentation, O_RDONLY | O_CLOEXEC);
        int rdErr = rd >= 0 ? 0 : errno; if (rd >= 0) close(rd);
        errno = 0; int rw = open(path.fileSystemRepresentation, O_RDWR | O_CLOEXEC);
        int rwErr = rw >= 0 ? 0 : errno; if (rw >= 0) close(rw);
        LOG(@"%@ uid=%d size=%lld O_RDONLY=%d(%d) O_RDWR=%d(%d %s)", path.lastPathComponent,
            st.st_uid, (long long)st.st_size, rd, rdErr, rw, rwErr, rw < 0 ? strerror(rwErr) : "");
    }

    CFStringRef sbDomain = CFSTR("com.apple.springboard");
    CFStringRef gpDomain = CFSTR(".GlobalPreferences");
    CFStringRef probeKey = CFSTR("CardFaceProbeCF");

    CFTypeRef sbKnown = CFPreferencesCopyAppValue(CFSTR("SBHomeLargeIcons"), sbDomain);
    CFTypeRef gpKnown = CFPreferencesCopyAppValue(CFSTR("AppleLanguages"), gpDomain);
    LOG(@"CFPref read SBHomeLargeIcons=%@ AppleLanguages=%@",
        sbKnown ? [NSString stringWithFormat:@"%@", sbKnown] : @"nil",
        gpKnown ? [NSString stringWithFormat:@"%@", gpKnown] : @"nil");
    if (sbKnown) CFRelease(sbKnown);
    if (gpKnown) CFRelease(gpKnown);

    if (writeMode) {
        CFPreferencesSetAppValue(probeKey, (__bridge CFPropertyListRef)@(YES), sbDomain);
        Boolean sbSync = CFPreferencesAppSynchronize(sbDomain);
        LOG(@"CFPref WRITE springboard sync=%d (no cleanup)", sbSync);
        CFPreferencesSetAppValue(CFSTR("FacetProbeGlobal"), (__bridge CFPropertyListRef)@(7), gpDomain);
        Boolean gpSync = CFPreferencesAppSynchronize(gpDomain);
        LOG(@"CFPref WRITE global sync=%d (no cleanup)", gpSync);
        sleep(3);
        NSData *d = [NSData dataWithContentsOfFile:@"/private/var/mobile/Library/Preferences/com.apple.springboard.plist"];
        LOG(@"springboard.plist after 3s = %lu bytes", (unsigned long)d.length);
    } else {
        CFTypeRef v = CFPreferencesCopyAppValue(probeKey, sbDomain);
        LOG(@"FRESH PROCESS read CardFaceProbeCF = %@", v ? [NSString stringWithFormat:@"%@", v] : @"nil");
        if (v) CFRelease(v);
        CFTypeRef g = CFPreferencesCopyAppValue(CFSTR("FacetProbeGlobal"), gpDomain);
        LOG(@"FRESH PROCESS read FacetProbeGlobal = %@", g ? [NSString stringWithFormat:@"%@", g] : @"nil");
        if (g) CFRelease(g);
    }

    if (cleanMode) {
        CFPreferencesSetAppValue(probeKey, NULL, sbDomain);
        CFPreferencesAppSynchronize(sbDomain);
        CFPreferencesSetAppValue(CFSTR("FacetProbeGlobal"), NULL, gpDomain);
        CFPreferencesAppSynchronize(gpDomain);
        LOG(@"cleaned probe keys");
    }

    // 目录级写测试（Library 租约下）
    NSString *tmp = @"/private/var/mobile/Library/Preferences/.facet-probe-write";
    BOOL w = [[@"x" dataUsingEncoding:NSUTF8StringEncoding] writeToFile:tmp atomically:NO];
    LOG(@"write new file in Preferences = %d errno=%d %s", w, w ? 0 : errno, w ? "" : strerror(errno));
    [[NSFileManager defaultManager] removeItemAtPath:tmp error:NULL];

    LOG(@"==== done ====");
}

@end

#pragma mark - 场景

@interface ProbeSceneDelegate : UIResponder <UIWindowSceneDelegate>
@property (nonatomic, strong) UIWindow *window;
@end

@implementation ProbeSceneDelegate

- (void)scene:(UIScene *)scene willConnectToSession:(UISceneSession *)session
      options:(UISceneConnectionOptions *)connectionOptions {
    if (![scene isKindOfClass:[UIWindowScene class]]) return;
    self.window = [[UIWindow alloc] initWithWindowScene:(UIWindowScene *)scene];
    self.window.rootViewController = [ProbeViewController new];
    [self.window makeKeyAndVisible];
}

@end

@interface ProbeAppDelegate : UIResponder <UIApplicationDelegate>
@end

@implementation ProbeAppDelegate

- (UISceneConfiguration *)application:(UIApplication *)application
    configurationForConnectingSceneSession:(UISceneSession *)session
                                   options:(UISceneConnectionOptions *)options {
    UISceneConfiguration *config = [[UISceneConfiguration alloc] initWithName:@"Default Configuration"
                                                                 sessionRole:session.role];
    config.delegateClass = [ProbeSceneDelegate class];
    return config;
}

@end

int main(int argc, char *argv[]) {
    @autoreleasepool {
        return UIApplicationMain(argc, argv, nil, NSStringFromClass([ProbeAppDelegate class]));
    }
}
