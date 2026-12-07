// Study Timer: a tiny always-on-top Pomodoro widget plus a menu bar item showing the countdown.
// The look and the timer logic live in index.html + timer.js (bundled as resources). Build: ./build.sh
// Command line: StudyTimer --config | --login on|off|status
// (Objective-C on purpose: it builds with only the Command Line Tools, no Xcode or Swift toolchain needed.)
#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#import <ServiceManagement/ServiceManagement.h>
#import <IOKit/pwr_mgt/IOPMLib.h>
#import <Carbon/Carbon.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/file.h>
#include <sys/stat.h>

static const CGFloat W = 204, H = 276;          // the widget at 100%, in points
static const CGFloat HC = 235;                  // compact height: below COMPACT the label and focus-length row are hidden (index.html)
static const CGFloat MIN_SCALE = 0.6, MAX_SCALE = 1.4, COMPACT = 0.8;
static CGFloat HeightFor(CGFloat s) { return round((s < COMPACT ? HC : H) * s); }

// The widget counts as on screen when a 40 x 40 pt piece of it is visible on some display.
static BOOL OnScreen(NSRect f) {
    for (NSScreen *s in NSScreen.screens) {
        NSRect i = NSIntersectionRect(f, s.visibleFrame);
        if (i.size.width >= 40 && i.size.height >= 40) return YES;
    }
    return NO;
}
// The size is remembered separately for "laptop screen only" and "a monitor is plugged in", and switches when that changes.
// New installs start at Mini on a laptop screen and at Medium with a monitor.
static const CGFloat MINI = 0.6;
static BOOL HasMonitor(void) {
    for (NSScreen *s in NSScreen.screens) {
        NSNumber *n = s.deviceDescription[@"NSScreenNumber"];
        if (n && !CGDisplayIsBuiltin(n.unsignedIntValue)) return YES;
    }
    return NO;
}
static NSString *ScaleKey(void) { return HasMonitor() ? @"scaleMonitor" : @"scaleLaptop"; }
// Seconds since the last keyboard, mouse or trackpad input (no permission needed). 0 while some app keeps the display
// awake, as a playing video or a call does: watching a lecture counts as being there.
static BOOL VideoKeepsDisplayAwake(void) {
    CFDictionaryRef a = NULL;
    if (IOPMCopyAssertionsStatus(&a) != kIOReturnSuccess || !a) return NO;
    NSDictionary *d = CFBridgingRelease(a);
    return [d[@"PreventUserIdleDisplaySleep"] intValue] > 0 || [d[@"NoDisplaySleepAssertion"] intValue] > 0;
}
static int IdleSeconds(void) {
    if (VideoKeepsDisplayAwake()) return 0;
    double s = CGEventSourceSecondsSinceLastEventType(kCGEventSourceStateCombinedSessionState, kCGAnyInputEventType);
    return s > 0 && s < 1e7 ? (int)s : 0;
}
static CGFloat SavedScale(void) {
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    double s = [ud doubleForKey:ScaleKey()];
    if (s <= 0 && [ud doubleForKey:@"scale"] > 0) {   // earlier versions kept one size: it becomes this setup's size
        s = [ud doubleForKey:@"scale"];
        [ud setDouble:s forKey:ScaleKey()];
        [ud removeObjectForKey:@"scale"];
    }
    if (s <= 0) s = HasMonitor() ? 1 : MINI;
    return MAX(MIN_SCALE, MIN(MAX_SCALE, round(s * 100) / 100));
}
// The display holding most of a frame (the menu bar's display if it is on none).
static NSScreen *ScreenFor(NSRect f) {
    NSScreen *best = NSScreen.screens.firstObject; CGFloat most = 0;
    for (NSScreen *s in NSScreen.screens) {
        NSRect i = NSIntersectionRect(f, s.visibleFrame);
        if (i.size.width * i.size.height > most) { most = i.size.width * i.size.height; best = s; }
    }
    return best;
}
// A new size for a frame, grown or shrunk from the corner nearest its display's corner, so a widget parked at the bottom
// right stays there when a monitor switches it from Mini to Medium and back.
static NSRect Resized(NSRect f, CGFloat w, CGFloat h) {
    NSScreen *s = ScreenFor(f);
    NSRect v = s ? s.visibleFrame : f;
    CGFloat x = NSMidX(f) > NSMidX(v) ? NSMaxX(f) - w : NSMinX(f);
    CGFloat y = NSMidY(f) > NSMidY(v) ? NSMaxY(f) - h : NSMinY(f);
    return NSMakeRect(x, y, w, h);
}
// Moves a frame the least it takes to sit wholly inside its display's usable area (clear of the menu bar and the Dock),
// so the buttons and the resize corner are always reachable.
static NSRect KeepInside(NSRect f) {
    NSScreen *s = ScreenFor(f);
    if (!s) return f;
    NSRect v = s.visibleFrame;
    if (NSMaxX(f) > NSMaxX(v)) f.origin.x = NSMaxX(v) - f.size.width;
    if (NSMinX(f) < NSMinX(v)) f.origin.x = NSMinX(v);
    if (NSMinY(f) < NSMinY(v)) f.origin.y = NSMinY(v);
    if (NSMaxY(f) > NSMaxY(v)) f.origin.y = NSMaxY(v) - f.size.height;
    return f;
}
// Writes all of d to the end of a file, creating it if needed. A write that fails partway is undone, so the file never
// ends in a cut-off line.
static BOOL AppendAll(NSString *path, NSData *d, int *err) {
    int fd = open(path.fileSystemRepresentation, O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, 0644);
    if (fd < 0) { *err = errno; return NO; }
    struct stat st;
    off_t size = fstat(fd, &st) == 0 ? st.st_size : -1;
    const char *p = d.bytes; size_t left = d.length; BOOL ok = YES;
    while (left > 0) {
        ssize_t n = write(fd, p, left);
        if (n < 0) { if (errno == EINTR) continue; *err = errno; ok = NO; break; }
        p += n; left -= (size_t)n;
    }
    if (!ok && size >= 0) ftruncate(fd, size);
    close(fd);
    return ok;
}
static NSRect HomeFrame(CGFloat w, CGFloat h) {   // bottom right of the screen with the menu bar
    NSScreen *s = NSScreen.screens.firstObject;
    NSRect v = s ? s.visibleFrame : NSMakeRect(0, 0, 1440, 900);
    return NSMakeRect(NSMaxX(v) - w - 14, NSMinY(v) + 14, w, h);
}

// The study log folder comes from Info.plist (build.sh writes it from local.conf or its default). A relative path would
// point at / (where macOS starts apps), so anything that isn't absolute falls back to the default.
static NSString *LogDir(void) {
    NSString *d = [NSBundle.mainBundle objectForInfoDictionaryKey:@"StudyTimerLogDir"];
    d = [d isKindOfClass:NSString.class] ? d.stringByExpandingTildeInPath : nil;
    if (!d.isAbsolutePath) d = [@"~/Library/Application Support/StudyTimer" stringByExpandingTildeInPath];
    return d;
}

static NSString *LoginStatus(void) {
    switch (SMAppService.mainAppService.status) {
        case SMAppServiceStatusEnabled: return @"on";
        case SMAppServiceStatusRequiresApproval: return @"needs approval in System Settings > General > Login Items";
        case SMAppServiceStatusNotFound: return @"off (not found)";
        default: return @"off";
    }
}

static int PrintConfig(void) {
    printf("app: %s\n", NSBundle.mainBundle.bundlePath.UTF8String);
    printf("bundle_id: %s\n", (NSBundle.mainBundle.bundleIdentifier ?: @"(none)").UTF8String);
    printf("log: %s\n", [LogDir() stringByAppendingPathComponent:@"study-log.jsonl"].UTF8String);
    printf("open_at_login: %s\n", LoginStatus().UTF8String);
    return 0;
}

static int LoginCommand(NSString *what) {
    SMAppService *svc = SMAppService.mainAppService;
    NSError *e = nil;
    if ([what isEqualToString:@"on"]) [svc registerAndReturnError:&e];
    else if ([what isEqualToString:@"off"]) [svc unregisterAndReturnError:&e];
    else if (![what isEqualToString:@"status"]) { fprintf(stderr, "usage: StudyTimer --login on|off|status\n"); return 2; }
    if (e && !([what isEqualToString:@"off"] && svc.status == SMAppServiceStatusNotRegistered))
        fprintf(stderr, "login item: %s\n", e.localizedDescription.UTF8String);
    printf("open_at_login: %s\n", LoginStatus().UTF8String);
    if ([what isEqualToString:@"on"] && svc.status == SMAppServiceStatusRequiresApproval) [SMAppService openSystemSettingsLoginItems];
    if ([what isEqualToString:@"on"]) return svc.status == SMAppServiceStatusEnabled ? 0 : 1;
    return 0;
}

// Transparent strip over the left of the title row: drag it to move the window.
@interface DragStrip : NSView @end
@implementation DragStrip
- (void)mouseDown:(NSEvent *)e { [self.window performWindowDragWithEvent:e]; }
- (void)resetCursorRects { [self addCursorRect:self.bounds cursor:NSCursor.openHandCursor]; }
@end

@class AppDelegate;
// Bottom-right corner: drag it to make the whole widget smaller or bigger (it keeps its shape and its top-left corner).
@interface ResizeGrip : NSView
@property (weak) AppDelegate *owner;
@end

// The page. A right-click on the widget opens the same menu as the menu bar countdown, which a crowded menu bar (or the
// notch) can hide.
@interface TimerWebView : WKWebView
@property (weak) id<NSMenuDelegate> owner;
@end
@implementation TimerWebView
- (void)willOpenMenu:(NSMenu *)menu withEvent:(NSEvent *)event { [self.owner menuNeedsUpdate:menu]; }
@end

@interface Panel : NSPanel @end
@implementation Panel
- (BOOL)canBecomeKeyWindow { return YES; }
@end

@interface AppDelegate : NSObject <NSApplicationDelegate, WKScriptMessageHandler, WKNavigationDelegate, NSMenuDelegate, NSPopoverDelegate>
@property (strong) Panel *panel;
@property (strong) WKWebView *web;
@property (strong) NSURL *page;
@property (strong) NSStatusItem *item;
@property (strong) NSPopover *tips;
@property (strong) NSDictionary *status;
@property (strong) NSString *logPath;
@property (nonatomic) BOOL hidden;
@property BOOL asleep;
@property BOOL logError;
@property BOOL checkDone;
@property int scriptErrors;
@property BOOL linesLost;
@property (strong) id tipsMonitor;
@property BOOL resizing;
@property (copy) NSString *pendingPath;
@property (strong) NSMutableArray<NSDate *> *reloads;
@property BOOL testMode;
@property (strong) id activity;
@property (strong) dispatch_source_t sigterm;
@property BOOL terminating;
@property BOOL flushed;
@property (nonatomic) CGFloat scale;
@property (strong) DragStrip *strip;
@property (strong) ResizeGrip *grip;
- (void)applyScale:(CGFloat)s save:(BOOL)save;
@end

@implementation AppDelegate
- (void)applicationDidFinishLaunching:(NSNotification *)n {
    NSString *speed = NSProcessInfo.processInfo.environment[@"STUDY_TIMER_SPEED"];   // test mode
    self.testMode = speed != nil;

    // One copy at a time: two copies would overwrite each other's saved history and log every stretch twice. The lock file
    // is in Application Support (macOS empties temp folders), test runs never take it, and macOS drops the lock when the
    // app quits or crashes. A copy that is still quitting gets 3 seconds to finish.
    NSString *support = [@"~/Library/Application Support/StudyTimer" stringByExpandingTildeInPath];
    if (!self.testMode) {
        [NSFileManager.defaultManager createDirectoryAtPath:support withIntermediateDirectories:YES attributes:nil error:nil];
        NSString *lock = [support stringByAppendingPathComponent:[NSBundle.mainBundle.bundleIdentifier stringByAppendingString:@".lock"]];
        int fd = open(lock.fileSystemRepresentation, O_RDWR | O_CREAT | O_CLOEXEC, 0600);   // stays open while the app runs
        if (fd >= 0) {
            int tries = 0;
            while (flock(fd, LOCK_EX | LOCK_NB) != 0) {
                if (++tries > 30) { printf("Study Timer is already running\n"); exit(0); }
                usleep(100000);
            }
        } else {   // no lock file: fall back to asking macOS which copies are running
            for (NSRunningApplication *a in [NSRunningApplication runningApplicationsWithBundleIdentifier:NSBundle.mainBundle.bundleIdentifier])
                if (a.processIdentifier != getpid()) { printf("Study Timer is already running (pid %d)\n", a.processIdentifier); exit(0); }
        }
    }

    // The study log: one JSON line per stretch of focus. Test runs write to a temp file instead. A line that can't be
    // written waits in a pending file in Application Support and goes into the log first once it can be written.
    if (self.testMode) {
        self.logPath = [NSTemporaryDirectory() stringByAppendingPathComponent:@"study-timer-test-log.jsonl"];
        self.pendingPath = [NSTemporaryDirectory() stringByAppendingPathComponent:@"study-timer-test-pending.jsonl"];
    } else {
        [NSFileManager.defaultManager createDirectoryAtPath:LogDir() withIntermediateDirectories:YES attributes:nil error:nil];
        self.logPath = [LogDir() stringByAppendingPathComponent:@"study-log.jsonl"];
        self.pendingPath = [support stringByAppendingPathComponent:[NSString stringWithFormat:@"pending-%@.jsonl", NSBundle.mainBundle.bundleIdentifier]];
    }
    [self appendLog:nil];   // lines kept from an earlier failure go in now, if the log can be written again

    // Size and place: the widget remembers its frame. Test runs start at 100% in the default spot and never save either,
    // so they can't move the real widget. A spot on a display that is gone falls back to the default.
    NSUserDefaults *ud = NSUserDefaults.standardUserDefaults;
    // A first launch (nothing saved yet) gets the tips bubble below; anyone who already used the app never does.
    BOOL firstRun = NO;
    if (!self.testMode && ![ud boolForKey:@"welcomed"]) {
        firstRun = YES;
        for (NSString *k in @[@"frame", @"origin", @"scale", @"scaleLaptop", @"scaleMonitor"]) if ([ud objectForKey:k]) firstRun = NO;
        if (!firstRun) [ud setBool:YES forKey:@"welcomed"];
    }
    _scale = self.testMode ? 1 : SavedScale();
    CGFloat w = round(W * _scale), h = HeightFor(_scale);
    NSString *saved = self.testMode ? nil : [ud stringForKey:@"frame"];
    NSString *oldOrigin = self.testMode ? nil : [ud stringForKey:@"origin"];   // earlier versions saved the bottom-left corner
    NSRect frame = HomeFrame(w, h);
    if (saved) { NSRect r = NSRectFromString(saved); if (r.size.width > 0 && r.size.height > 0) frame = Resized(r, w, h); }
    else if (oldOrigin) frame.origin = NSPointFromString(oldOrigin);
    frame = OnScreen(frame) ? KeepInside(frame) : HomeFrame(w, h);
    self.panel = [[Panel alloc] initWithContentRect:frame
                                          styleMask:NSWindowStyleMaskBorderless | NSWindowStyleMaskNonactivatingPanel
                                            backing:NSBackingStoreBuffered defer:NO];
    self.panel.level = NSFloatingWindowLevel;
    self.panel.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces | NSWindowCollectionBehaviorFullScreenAuxiliary;
    self.panel.opaque = NO;
    self.panel.backgroundColor = NSColor.clearColor;
    self.panel.hasShadow = NO;
    self.panel.hidesOnDeactivate = NO;
    self.panel.becomesKeyOnlyIfNeeded = YES;

    WKWebViewConfiguration *config = [WKWebViewConfiguration new];
    [config.userContentController addScriptMessageHandler:self name:@"app"];
    TimerWebView *web = [[TimerWebView alloc] initWithFrame:NSMakeRect(0, 0, w, h) configuration:config];
    web.owner = self;
    self.web = web;
    [self.web setValue:@NO forKey:@"drawsBackground"];
    self.web.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    self.web.navigationDelegate = self;   // only the timer page may load (see decidePolicyForNavigationAction)

    NSView *root = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, w, h)];
    NSMenu *rightClick = [NSMenu new];   // a right-click on the move dots or the resize corner gets the menu too
    rightClick.delegate = self;
    root.menu = rightClick;
    [root addSubview:self.web];
    self.strip = [[DragStrip alloc] initWithFrame:NSMakeRect(0, H - 27, 92, 22)];   // leaves the today total, flames and x clickable
    [root addSubview:self.strip];
    self.grip = [[ResizeGrip alloc] initWithFrame:NSMakeRect(W - 22, 0, 22, 22)];
    self.grip.owner = self;
    [root addSubview:self.grip];
    self.panel.contentView = root;

    NSURL *res = NSBundle.mainBundle.resourceURL;
    NSURL *url = [res URLByAppendingPathComponent:@"index.html"];
    if (speed) url = [NSURL URLWithString:[url.absoluteString stringByAppendingFormat:@"?speed=%@", speed]];
    self.page = url;
    [self.web loadFileURL:url allowingReadAccessToURL:res];
    __weak typeof(self) weakSelf = self;
    [self applyScale:_scale save:NO];
    [self.panel orderFrontRegardless];

    // Keep the timer exact when the Mac is idle (no App Nap), but let the Mac sleep; after a sleep the page is told so the gap isn't counted.
    self.activity = [NSProcessInfo.processInfo beginActivityWithOptions:NSActivityUserInitiatedAllowingIdleSystemSleep reason:@"study timer"];
    NSNotificationCenter *wc = NSWorkspace.sharedWorkspace.notificationCenter;
    [wc addObserverForName:NSWorkspaceDidWakeNotification object:nil queue:nil usingBlock:^(NSNotification *note) { [weakSelf js:@"wake"]; }];
    // Away detection: every 5 s the page hears how long the Mac has gone without input (it decides what that means).
    // Test runs get idle= commands instead, so whoever is at this Mac can't change a test.
    if (!self.testMode) {
        NSTimer *idle = [NSTimer scheduledTimerWithTimeInterval:5 repeats:YES block:^(NSTimer *t) { [weakSelf js:[NSString stringWithFormat:@"idle=%d", IdleSeconds()]]; }];
        idle.tolerance = 1;
    }
    // Animations pause while the displays sleep (and while the widget is hidden, see setHidden:).
    [wc addObserverForName:NSWorkspaceScreensDidSleepNotification object:nil queue:nil usingBlock:^(NSNotification *note) { weakSelf.asleep = YES; [weakSelf js:@"asleep=1"]; }];
    [wc addObserverForName:NSWorkspaceScreensDidWakeNotification object:nil queue:nil usingBlock:^(NSNotification *note) { weakSelf.asleep = NO; [weakSelf js:@"asleep=0"]; }];
    // A monitor was plugged in or out, or displays were rearranged: use that setup's size, and keep the widget wholly on a
    // screen (back at the default spot if its display is gone).
    [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationDidChangeScreenParametersNotification object:nil queue:nil
        usingBlock:^(NSNotification *note) {
            if (NSScreen.screens.count == 0) return;   // mid-change; another notice follows
            weakSelf.resizing = NO;
            if (!weakSelf.testMode) { CGFloat s = SavedScale(); if (fabs(s - weakSelf.scale) > 0.001) [weakSelf applyScale:s save:NO]; }
            NSRect f = weakSelf.panel.frame, g = OnScreen(f) ? KeepInside(f) : HomeFrame(f.size.width, f.size.height);
            if (!NSEqualRects(f, g)) [weakSelf.panel setFrame:g display:YES];
        }];

    // Quitting by any route (menu, logout, shutdown, SIGTERM from setup.sh) writes the open stretch to the log first.
    signal(SIGTERM, SIG_IGN);
    self.sigterm = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, SIGTERM, 0, dispatch_get_main_queue());
    dispatch_source_set_event_handler(self.sigterm, ^{ [weakSelf flushThenQuit]; });
    dispatch_resume(self.sigterm);

    // Menu bar: flame + countdown; click for the menu.
    self.item = [NSStatusBar.systemStatusBar statusItemWithLength:NSVariableStatusItemLength];
    self.item.button.font = [NSFont monospacedDigitSystemFontOfSize:12 weight:NSFontWeightMedium];
    self.item.button.imagePosition = NSImageLeft;
    [self setIcon:@"flame.fill" title:@" --:--"];
    NSMenu *menu = [NSMenu new];
    menu.delegate = self;
    self.item.menu = menu;
    // Control-Option-Command-H hides or shows the widget from any app (no permission needed). Not Command-H: this app is
    // never in front, so that would hide whatever app is. Test runs leave it to the real timer.
    if (!self.testMode) {
        EventTypeSpec spec = { kEventClassKeyboard, kEventHotKeyPressed };
        InstallApplicationEventHandler(&HotKeyPressed, 1, &spec, (__bridge void *)self, NULL);
        EventHotKeyRef ref = NULL;
        RegisterEventHotKey(kVK_ANSI_H, controlKey | optionKey | cmdKey, (EventHotKeyID){ 'STmr', 1 }, GetApplicationEventTarget(), 0, &ref);
    }
    // STUDY_TIMER_INVISIBLE=1 (test runs only): no widget and no menu bar item on screen, so a test never gets in the
    // way of someone using the Mac. The page still runs as usual.
    if (self.testMode && [NSProcessInfo.processInfo.environment[@"STUDY_TIMER_INVISIBLE"] isEqualToString:@"1"]) {
        self.panel.alphaValue = 0; self.panel.ignoresMouseEvents = YES; self.item.visible = NO;
    }

    [NSNotificationCenter.defaultCenter addObserverForName:NSWindowDidMoveNotification object:self.panel queue:nil
        usingBlock:^(NSNotification *note) { [weakSelf savePlace]; }];
    if (firstRun)
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{ [weakSelf showTips]; });
    if (speed) {
        printf("WINDOW_ID %ld\n", (long)self.panel.windowNumber);
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            printf("STATUS_WINDOW_ID %ld\n", (long)weakSelf.item.button.window.windowNumber); fflush(stdout); });
        printf("LOG %s\n", self.logPath.UTF8String);
        fflush(stdout);
        // STUDY_TIMER_TEST_CMDS="70:keep,85:play,95:mon=Pikachu" runs commands at those seconds (tests only)
        for (NSString *pair in [NSProcessInfo.processInfo.environment[@"STUDY_TIMER_TEST_CMDS"] componentsSeparatedByString:@","]) {
            NSRange colon = [pair rangeOfString:@":"];
            if (colon.location == NSNotFound) continue;
            double at = [[pair substringToIndex:colon.location] doubleValue];
            NSString *cmd = [pair substringFromIndex:colon.location + 1];
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(at * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                if ([cmd isEqualToString:@"hide"]) [weakSelf setHidden:YES];
                else if ([cmd isEqualToString:@"show"]) [weakSelf setHidden:NO];
                else if ([cmd isEqualToString:@"quit"]) [weakSelf flushThenQuit];
                else if ([cmd hasPrefix:@"scale="]) [weakSelf applyScale:[[cmd substringFromIndex:6] doubleValue] save:NO];
                else if ([cmd isEqualToString:@"tips"]) [weakSelf showTips];
                else if ([cmd isEqualToString:@"closetips"]) [weakSelf.tips close];
                else if ([cmd isEqualToString:@"idlecheck"]) { printf("IDLE %d video %d\n", IdleSeconds(), VideoKeepsDisplayAwake()); }
                else if ([cmd isEqualToString:@"rightclick"]) {   // what a right-click on the widget would show
                    NSMenu *m = [[NSMenu alloc] initWithTitle:@""];
                    [m addItemWithTitle:@"Reload" action:nil keyEquivalent:@""];   // WebKit's own items get replaced
                    [weakSelf.web willOpenMenu:m withEvent:[NSApp currentEvent]];
                    NSMutableArray *t = [NSMutableArray new];
                    for (NSMenuItem *i in m.itemArray) if (!i.isSeparatorItem) [t addObject:i.title];
                    printf("MENU %s\n", [t componentsJoinedByString:@" | "].UTF8String);
                }
                else [weakSelf js:cmd];
                printf("CMD %s at %.1f\n", cmd.UTF8String, NSDate.date.timeIntervalSince1970); fflush(stdout);
            });
        }
    }
}

// Quitting writes the open stretch to the log first. Our own quits (menu, SIGTERM from setup.sh, tests) flush and then
// terminate directly; quits macOS starts (logout, shutdown) take the NSTerminateLater path. Never call terminate: from
// inside a main-queue block while it can answer NSTerminateLater: that nests a modal run loop the queue can't drain.
- (void)flushThenQuit {
    if (self.terminating) return;
    self.terminating = YES;
    __weak typeof(self) weakSelf = self;
    void (^quit)(void) = ^{
        if (weakSelf.flushed) return;
        weakSelf.flushed = YES;
        // a self-test run that never reported back failed (a script error stopped it), so it must not exit 0
        if (weakSelf.testMode && !weakSelf.checkDone && [NSProcessInfo.processInfo.environment[@"STUDY_TIMER_CHECK_EXIT"] isEqualToString:@"1"]) {
            printf("ERROR the self-test never finished\n"); fflush(stdout); exit(1);
        }
        [NSApp terminate:nil];
    };
    [self.web evaluateJavaScript:@"cmd('flush')" completionHandler:^(id r, NSError *e) {
        // give WebKit about a second to write the saved state to disk, so the flushed stretch is never logged twice
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), quit);
    }];
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), quit);   // never hang
}
- (void)replyTerminate {
    if (self.flushed) return;
    self.flushed = YES;
    [NSApp replyToApplicationShouldTerminate:YES];
}
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)app {
    if (!self.web || self.flushed) return NSTerminateNow;
    self.terminating = YES;
    NSArray *modes = @[NSDefaultRunLoopMode, NSModalPanelRunLoopMode];
    [self.web evaluateJavaScript:@"cmd('flush')" completionHandler:nil];
    [self performSelector:@selector(replyTerminate) withObject:nil afterDelay:1.0 inModes:modes];
    return NSTerminateLater;
}

// Scales the whole widget: the window resizes and the page zooms. Small sizes get a shorter window, and index.html's
// max-height media query hides the label and the focus-length row there (it sees 235 CSS px instead of 276). Dragging the
// corner keeps the top-left still; any other size change grows from the corner nearest the screen's, and stays on screen.
- (void)applyScale:(CGFloat)s save:(BOOL)save {
    s = MAX(MIN_SCALE, MIN(MAX_SCALE, round(s * 100) / 100));
    CGFloat w = round(W * s), h = HeightFor(s);
    NSRect f = self.panel.frame;
    [self.panel setFrame:self.resizing ? NSMakeRect(f.origin.x, NSMaxY(f) - h, w, h) : KeepInside(Resized(f, w, h)) display:YES];
    self.web.frame = NSMakeRect(0, 0, w, h);
    self.web.pageZoom = s;
    self.strip.frame = NSMakeRect(0, h - 27 * s, 92 * s, 22 * s);
    self.grip.frame = NSMakeRect(w - 22 * s, 0, 22 * s, 22 * s);
    [self.panel invalidateCursorRectsForView:self.strip];
    [self.panel invalidateCursorRectsForView:self.grip];
    _scale = s;
    if (save && !self.testMode) [NSUserDefaults.standardUserDefaults setDouble:s forKey:ScaleKey()];
    if (save) [self savePlace];
}
// Saves the widget's frame. Test runs never save.
- (void)savePlace {
    if (self.testMode) return;
    [NSUserDefaults.standardUserDefaults setObject:NSStringFromRect(self.panel.frame) forKey:@"frame"];
    [NSUserDefaults.standardUserDefaults removeObjectForKey:@"origin"];
}

// Only the timer's own page may load. WebKit would otherwise open a file or link dropped onto the widget in its place.
- (void)webView:(WKWebView *)w decidePolicyForNavigationAction:(WKNavigationAction *)a decisionHandler:(void (^)(WKNavigationActionPolicy))decide {
    NSURL *u = a.request.URL;
    NSString *res = [NSBundle.mainBundle.resourceURL.URLByStandardizingPath.path stringByAppendingString:@"/"];
    BOOL ours = u.isFileURL && [u.URLByStandardizingPath.path hasPrefix:res];
    decide(ours ? WKNavigationActionPolicyAllow : WKNavigationActionPolicyCancel);
}
// If WebKit's page process dies (a crash, memory pressure), load the page again: its state is saved, so the timer carries
// on. After 3 reloads within a minute the next one waits a minute, so a page that keeps crashing can't spin the CPU.
- (void)webViewWebContentProcessDidTerminate:(WKWebView *)w {
    if (!self.reloads) self.reloads = [NSMutableArray new];
    [self.reloads filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSDate *d, NSDictionary *b) { return -d.timeIntervalSinceNow < 60; }]];
    double wait = self.reloads.count >= 3 ? 60 : 0;
    [self.reloads addObject:[NSDate dateWithTimeIntervalSinceNow:wait]];
    if (self.testMode) { printf("RELOAD the page process ended; reloading in %.0f s\n", wait); fflush(stdout); }
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(wait * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf.web loadFileURL:weakSelf.page allowingReadAccessToURL:NSBundle.mainBundle.resourceURL];
    });
}
// After every load, tell the page what only the app knows.
- (void)webView:(WKWebView *)w didFinishNavigation:(WKNavigation *)n {
    [self js:self.hidden ? @"hidden=1" : @"hidden=0"];
    [self js:self.asleep ? @"asleep=1" : @"asleep=0"];
    if (self.tips.shown) [self js:@"tips=1"];
    if (self.testMode) {   // tests only: which page process is ours, so a test can end exactly that one
        @try { printf("WEB_PID %d\n", [[w valueForKey:@"_webProcessIdentifier"] intValue]); fflush(stdout); } @catch (NSException *x) {}
    }
}

- (void)setIcon:(NSString *)symbol title:(NSString *)title {
    NSImage *img = [NSImage imageWithSystemSymbolName:symbol accessibilityDescription:@"Study Timer"];
    img.template = YES;
    self.item.button.image = img;
    self.item.button.title = title;
}

// Hidden = invisible and click-through, but still on screen, so the page's timers keep running at full speed.
- (void)setHidden:(BOOL)h {
    _hidden = h;
    self.panel.alphaValue = h ? 0 : 1;
    self.panel.ignoresMouseEvents = h;
    [self js:h ? @"hidden=1" : @"hidden=0"];
    if (!h) [self.panel orderFrontRegardless];
}

- (BOOL)applicationShouldHandleReopen:(NSApplication *)app hasVisibleWindows:(BOOL)flag {   // opening the app again shows the widget
    [self setHidden:NO];
    return NO;
}

- (void)js:(NSString *)c {   // runs cmd(c) in the page; the argument is passed as data, so names with quotes are safe
    [self.web callAsyncJavaScript:@"cmd(c)" arguments:@{@"c": c} inFrame:nil inContentWorld:WKContentWorld.pageWorld completionHandler:nil];
}

// Appends one line (only ever appends: the log is never rewritten); nil only retries kept lines. Lines that couldn't be
// written earlier wait in the pending file (always written whole) and go in first, in order. When the log can't be
// written, everything waiting is kept, and the menu says so until it gets in.
- (void)appendLog:(NSString *)line {
    NSFileManager *fm = NSFileManager.defaultManager;
    BOOL hasPending = [fm fileExistsAtPath:self.pendingPath];
    NSData *pending = hasPending ? [NSData dataWithContentsOfFile:self.pendingPath] : nil;
    BOOL unreadable = hasPending && !pending;
    NSMutableData *all = [NSMutableData dataWithData:pending ?: [NSData data]];
    if (line) [all appendData:[[line stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding]];
    if (!all.length) {   // nothing to write (an empty pending file is just removed)
        if (pending) [fm removeItemAtPath:self.pendingPath error:nil];
        self.logError = unreadable; self.linesLost = NO;
        return;
    }
    int err = 0;
    BOOL ok = AppendAll(self.logPath, all, &err), kept = YES;
    if (ok && pending && ![fm removeItemAtPath:self.pendingPath error:nil]) [[NSData data] writeToFile:self.pendingPath atomically:YES];
    if (!ok) kept = !unreadable && [all writeToFile:self.pendingPath atomically:YES];
    if (!ok && !self.logError) NSLog(@"Study Timer: can't write the study log %@: %s", self.logPath, strerror(err));
    if (!ok && !kept) NSLog(@"Study Timer: can't keep the study log's lines for later either (%@)", self.pendingPath);
    if (!ok && self.testMode) { printf("LOG_ERROR %s\n", strerror(err)); if (!kept) printf("LOG_LOST\n"); fflush(stdout); }
    self.logError = !ok || unreadable;
    self.linesLost = !ok && !kept;
}

- (void)userContentController:(WKUserContentController *)c didReceiveScriptMessage:(WKScriptMessage *)m {
    if (!m.frameInfo.isMainFrame || !m.frameInfo.request.URL.isFileURL) return;   // only the timer page itself
    NSString *msg = [m.body isKindOfClass:NSString.class] ? m.body : @"";
    if ([msg isEqualToString:@"hide"]) [self setHidden:YES];
    else if ([msg isEqualToString:@"chime-focus-done"]) [[NSSound soundNamed:@"Glass"] play];
    else if ([msg isEqualToString:@"chime-break-done"]) [[NSSound soundNamed:@"Hero"] play];
    else if ([msg hasPrefix:@"log:"]) [self appendLog:[msg substringFromIndex:4]];
    else if ([msg hasPrefix:@"error:"] && self.testMode) { self.scriptErrors++; printf("ERROR %s\n", [msg substringFromIndex:6].UTF8String); fflush(stdout); }
    else if ([msg hasPrefix:@"check:"] && self.testMode) { printf("CHECK %s\n", [msg substringFromIndex:6].UTF8String); fflush(stdout); }
    else if ([msg hasPrefix:@"check-done:"] && self.testMode) {
        int problems = [[msg substringFromIndex:11] intValue] + self.scriptErrors;   // a script error counts as a problem too
        self.checkDone = YES;
        printf("CHECK_DONE %d\n", problems); fflush(stdout);
        if ([NSProcessInfo.processInfo.environment[@"STUDY_TIMER_CHECK_EXIT"] isEqualToString:@"1"]) exit(problems ? 1 : 0);
    }
    else if ([msg hasPrefix:@"status:"]) {
        NSData *d = [[msg substringFromIndex:7] dataUsingEncoding:NSUTF8StringEncoding];
        NSDictionary *s = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
        if (![s isKindOfClass:NSDictionary.class] || ![s[@"phase"] isKindOfClass:NSString.class] || ![s[@"time"] isKindOfClass:NSString.class]) return;
        self.status = s;
        if (self.testMode) { printf("STATUS %s\n", [msg substringFromIndex:7].UTF8String); fflush(stdout); }
        NSString *phase = s[@"phase"];
        BOOL running = [s[@"running"] boolValue];
        NSString *icon = [s[@"awaySince"] doubleValue] > 0 ? @"figure.walk" : !running ? @"pause.fill" : [phase isEqualToString:@"break"] ? @"moon.zzz.fill" : @"flame.fill";
        [self setIcon:icon title:[@" " stringByAppendingString:s[@"time"] ?: @""]];
    }
}

// ---------- the menu ----------
- (NSMenuItem *)add:(NSMenu *)m title:(NSString *)t action:(SEL)a {
    NSMenuItem *i = [m addItemWithTitle:t action:a keyEquivalent:@""];
    i.target = self;
    return i;
}
- (void)menuNeedsUpdate:(NSMenu *)m {
    [m removeAllItems];
    if (self.logError) [self appendLog:nil];   // maybe the folder works again
    NSDictionary *s = self.status ?: @{};
    NSString *phase = s[@"phase"] ?: @"focus";
    BOOL running = [s[@"running"] boolValue];
    // status (the countdown itself is in the menu bar and on the widget)
    NSInteger done = [s[@"done"] integerValue];
    NSMenuItem *t = [m addItemWithTitle:[NSString stringWithFormat:@"Today: %@ Focused, %ld Session%@", s[@"today"] ?: @"0m", (long)done, done == 1 ? @"" : @"s"] action:nil keyEquivalent:@""];
    t.enabled = NO;
    double awaySince = [s[@"awaySince"] doubleValue];
    if (awaySince > 0) {
        NSMenuItem *a = [m addItemWithTitle:[@"Away Since " stringByAppendingString:[NSDateFormatter localizedStringFromDate:[NSDate dateWithTimeIntervalSince1970:awaySince / 1000]
            dateStyle:NSDateFormatterNoStyle timeStyle:NSDateFormatterShortStyle]] action:nil keyEquivalent:@""];
        a.enabled = NO;
    }
    if (self.logError)
        [self add:m title:self.linesLost ? @"Study Log Can't Be Saved (Disk Full?): Show Folder" : @"Study Log Can't Be Saved: Show Folder" action:@selector(doLogFolder)];
    [m addItem:NSMenuItem.separatorItem];

    // actions
    [self add:m title:running ? @"Pause" : @"Resume" action:@selector(doPlay)];
    [self add:m title:[phase isEqualToString:@"focus"] ? @"Skip to Break" : [phase isEqualToString:@"over"] ? @"Start Break" : @"Skip to Focus" action:@selector(doSkip)];
    if ([phase isEqualToString:@"break"]) [self add:m title:@"Keep Going" action:@selector(doKeep)];
    NSInteger askMin = [s[@"askMin"] integerValue];
    if (askMin > 0) [self add:m title:[NSString stringWithFormat:@"Count %ld Minute%@ Away as Focus", (long)askMin, askMin == 1 ? @"" : @"s"] action:@selector(doCountAway)];
    [m addItem:NSMenuItem.separatorItem];

    // settings
    NSArray *sets = [s[@"sets"] isKindOfClass:NSArray.class] ? s[@"sets"] : @[];
    if (sets.count) {   // which Pokemon show up; Weekly Mix brings a new cast every Monday
        NSMenuItem *pk = [m addItemWithTitle:@"Pokemon Set" action:nil keyEquivalent:@""];
        NSMenu *sub = [NSMenu new];
        for (id entry in sets) {   // each entry is [name, how many Pokemon it has]
            if (![entry isKindOfClass:NSArray.class] || [entry count] < 2 || ![entry[0] isKindOfClass:NSString.class]) continue;
            NSMenuItem *i = [self add:sub title:[NSString stringWithFormat:@"%@ (%@)", entry[0], entry[1]] action:@selector(doSet:)];
            i.representedObject = entry[0];
            i.state = [entry[0] isEqual:s[@"set"]] ? NSControlStateValueOn : NSControlStateValueOff;
        }
        if ([s[@"weekly"] boolValue]) {
            [sub addItem:NSMenuItem.separatorItem];
            [self add:sub title:@"Shuffle This Week" action:@selector(doShuffle)];
        }
        pk.submenu = sub;
    }
    NSMenuItem *size = [m addItemWithTitle:@"Size" action:nil keyEquivalent:@""];
    NSMenu *sizes = [NSMenu new];
    // Mini drops the label and the length row; Small is the smallest size that keeps them.
    for (NSArray *p in @[@[@"Mini", @(MINI)], @[@"Small", @0.8], @[@"Medium", @1.0], @[@"Large", @1.25]]) {
        NSMenuItem *i = [self add:sizes title:p[0] action:@selector(doSize:)];
        i.representedObject = p[1];
        double v = [p[1] doubleValue];   // near a size, and on the same side of the compact layout
        i.state = fabs(self.scale - v) < 0.03 && (self.scale < COMPACT) == (v < COMPACT) ? NSControlStateValueOn : NSControlStateValueOff;
    }
    size.submenu = sizes;
    // Lengths live here too, because Mini hides the widget's focus-length row. A length set on the widget that isn't in
    // the list shows up in it, checked.
    NSMenuItem *len = [m addItemWithTitle:@"Session Length" action:nil keyEquivalent:@""];
    NSMenu *lens = [NSMenu new];
    NSInteger focusMin = [s[@"focusMin"] integerValue], breakMin = [s[@"breakMin"] integerValue];
    NSMutableArray *focusLens = [@[@25, @30, @45, @50, @60, @75, @90, @120] mutableCopy];
    if (focusMin > 0 && ![focusLens containsObject:@(focusMin)]) { [focusLens addObject:@(focusMin)]; [focusLens sortUsingSelector:@selector(compare:)]; }
    for (NSNumber *n in focusLens) {
        NSMenuItem *i = [self add:lens title:[NSString stringWithFormat:@"Focus %@ Minutes", n] action:@selector(doFocusLen:)];
        i.representedObject = n;
        i.state = focusMin == n.integerValue ? NSControlStateValueOn : NSControlStateValueOff;
    }
    [lens addItem:NSMenuItem.separatorItem];
    for (NSNumber *n in @[@5, @10]) {
        NSMenuItem *i = [self add:lens title:[NSString stringWithFormat:@"Break %@ Minutes", n] action:@selector(doBreakLen:)];
        i.representedObject = n;
        i.state = breakMin == n.integerValue ? NSControlStateValueOn : NSControlStateValueOff;
    }
    len.submenu = lens;
    // Pause When Away: how long the Mac goes without keyboard, mouse or trackpad input before focus stops counting.
    NSMenuItem *aw = [m addItemWithTitle:@"Pause When Away" action:nil keyEquivalent:@""];
    NSMenu *aws = [NSMenu new];
    NSInteger awayMin = [s[@"awayMin"] isKindOfClass:NSNumber.class] ? [s[@"awayMin"] integerValue] : 15;
    for (NSNumber *n in @[@0, @5, @10, @15, @20, @30]) {
        NSMenuItem *i = [self add:aws title:n.integerValue ? [NSString stringWithFormat:@"After %@ Minutes", n] : @"Never" action:@selector(doAway:)];
        i.representedObject = n;
        i.state = awayMin == n.integerValue ? NSControlStateValueOn : NSControlStateValueOff;
        if (!n.integerValue) [aws addItem:NSMenuItem.separatorItem];
    }
    aw.submenu = aws;
    NSMenuItem *calm = [self add:m title:@"Calm Scenery" action:@selector(doCalm)];
    calm.state = [s[@"calm"] boolValue] ? NSControlStateValueOn : NSControlStateValueOff;
    NSMenuItem *login = [self add:m title:@"Open at Login" action:@selector(doLogin)];
    login.state = SMAppService.mainAppService.status == SMAppServiceStatusEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    [m addItem:NSMenuItem.separatorItem];

    // info
    [self add:m title:@"Show Tips" action:@selector(showTips)];
    [self add:m title:@"Open Study Log" action:@selector(doLog)];
    [m addItem:NSMenuItem.separatorItem];

    // window: the Hide and Quit pair that ends every app menu
    NSMenuItem *hide = [self add:m title:self.hidden ? @"Show Widget" : @"Hide Widget" action:@selector(doToggle)];
    hide.keyEquivalent = @"h";
    hide.keyEquivalentModifierMask = NSEventModifierFlagControl | NSEventModifierFlagOption | NSEventModifierFlagCommand;
    NSMenuItem *quit = [self add:m title:@"Quit Study Timer" action:@selector(doQuit)];
    quit.keyEquivalent = @"q";
}
- (void)doPlay { [self js:@"play"]; }
- (void)doSkip { [self js:@"skip"]; }
- (void)doKeep { [self js:@"keep"]; }
- (void)doSet:(NSMenuItem *)i { [self js:[@"set=" stringByAppendingString:i.representedObject]]; }
- (void)doShuffle { [self js:@"shuffle"]; }
- (void)doCalm { [self js:@"calm"]; }
- (void)doSize:(NSMenuItem *)i { self.resizing = NO; [self applyScale:[i.representedObject doubleValue] save:YES]; }
- (void)doFocusLen:(NSMenuItem *)i { [self js:[NSString stringWithFormat:@"focus=%@", i.representedObject]]; }
- (void)doAway:(NSMenuItem *)i { [self js:[NSString stringWithFormat:@"away=%@", i.representedObject]]; }
- (void)doCountAway { [self js:@"countaway"]; }
- (void)doBreakLen:(NSMenuItem *)i { [self js:[NSString stringWithFormat:@"breakmin=%@", i.representedObject]]; }
- (void)doToggle { [self setHidden:!self.hidden]; }
static OSStatus HotKeyPressed(EventHandlerCallRef next, EventRef e, void *me) {
    AppDelegate *d = (__bridge AppDelegate *)me;
    dispatch_async(dispatch_get_main_queue(), ^{ [d doToggle]; });
    return noErr;
}
- (void)doLogFolder {   // the log's folder, or the nearest one that exists
    NSString *dir = self.logPath.stringByDeletingLastPathComponent;
    while (dir.length > 1 && ![NSFileManager.defaultManager fileExistsAtPath:dir]) dir = dir.stringByDeletingLastPathComponent;
    [NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:dir]];
}
- (void)doLog {
    if (![NSFileManager.defaultManager fileExistsAtPath:self.logPath]) [self appendLog:@"{\"note\":\"study log started\"}"];
    [NSWorkspace.sharedWorkspace activateFileViewerSelectingURLs:@[[NSURL fileURLWithPath:self.logPath]]];
}
- (void)doLogin {
    NSError *e = nil;
    SMAppService *svc = SMAppService.mainAppService;
    if (svc.status == SMAppServiceStatusEnabled) [svc unregisterAndReturnError:&e];
    else [svc registerAndReturnError:&e];
    if (e || svc.status == SMAppServiceStatusRequiresApproval) [SMAppService openSystemSettingsLoginItems];
}
- (void)doQuit { [self flushThenQuit]; }

// The tips bubble: how to move, resize and find everything, beside the widget, in normal-size text whatever size the
// widget is. The widget's dots and corner glow while it is open. It shows once on a first launch; Show Tips brings it back.
- (void)showTips {
    if (self.tips.shown) return;
    if (self.hidden) [self setHidden:NO];
    NSTextField *title = [NSTextField labelWithString:@"Study Timer is running"];
    title.font = [NSFont boldSystemFontOfSize:13];
    NSMutableArray *views = [NSMutableArray arrayWithObject:title];
    for (NSArray *tip in @[@[@"Move it:", @" drag the dots at its top left."],
                           @[@"Resize it:", @" drag its bottom-right corner, or pick a size under Size in the menu."],
                           @[@"The menu:", @" right-click the widget, or click its countdown in the menu bar, for pause, skip, Pokemon sets, session length and Pause When Away."],
                           @[@"Hide or quit:", @" the x hides it, and Control-Option-Command-H shows it again (from any app). Quit is at the bottom of the menu."]]) {
        NSMutableAttributedString *a = [[NSMutableAttributedString alloc] initWithString:tip[0]
            attributes:@{NSFontAttributeName: [NSFont boldSystemFontOfSize:12], NSForegroundColorAttributeName: NSColor.labelColor}];
        [a appendAttributedString:[[NSAttributedString alloc] initWithString:tip[1]
            attributes:@{NSFontAttributeName: [NSFont systemFontOfSize:12], NSForegroundColorAttributeName: NSColor.labelColor}]];
        NSTextField *t = [NSTextField wrappingLabelWithString:@""];
        t.attributedStringValue = a;
        t.preferredMaxLayoutWidth = 280;
        [t.widthAnchor constraintEqualToConstant:280].active = YES;
        [views addObject:t];
    }
    NSButton *ok = [NSButton buttonWithTitle:@"Got it" target:self action:@selector(closeTips)];
    ok.keyEquivalent = @"\r";
    NSStackView *row = [NSStackView new];
    [row addView:ok inGravity:NSStackViewGravityTrailing];
    [row.widthAnchor constraintEqualToConstant:280].active = YES;
    [views addObject:row];
    NSStackView *stack = [NSStackView stackViewWithViews:views];
    stack.orientation = NSUserInterfaceLayoutOrientationVertical;
    stack.alignment = NSLayoutAttributeLeading;
    stack.spacing = 7;
    [stack setCustomSpacing:10 afterView:title];
    stack.edgeInsets = NSEdgeInsetsMake(14, 16, 14, 16);
    [stack.widthAnchor constraintEqualToConstant:280 + 32].active = YES;   // both side margins (a leading stack drops the right one)
    NSViewController *vc = [NSViewController new];
    vc.view = stack;
    NSPopover *p = [NSPopover new];
    p.contentViewController = vc;
    p.contentSize = stack.fittingSize;
    p.behavior = NSPopoverBehaviorTransient;   // a click anywhere else closes it too
    p.delegate = self;
    self.tips = p;
    // Beside the widget (left of it, or wherever there is room): it is always on screen, unlike the menu bar countdown,
    // which a crowded menu bar can hide.
    NSView *anchor = self.panel.contentView;
    [p showRelativeToRect:anchor.bounds ofView:anchor preferredEdge:NSRectEdgeMinX];
    if (!self.testMode) [NSUserDefaults.standardUserDefaults setBool:YES forKey:@"welcomed"];
    __weak typeof(self) weakSelf = self;   // the app is in the background, so watch for clicks elsewhere to close it
    self.tipsMonitor = [NSEvent addGlobalMonitorForEventsMatchingMask:NSEventMaskLeftMouseDown | NSEventMaskRightMouseDown
                                                              handler:^(NSEvent *e) { [weakSelf.tips close]; }];
    [self js:@"tips=1"];
    if (self.testMode) { printf("TIPS shown\n"); fflush(stdout); }
}
- (void)closeTips { [self.tips close]; }
- (void)popoverDidClose:(NSNotification *)n {
    if (self.tipsMonitor) { [NSEvent removeMonitor:self.tipsMonitor]; self.tipsMonitor = nil; }
    self.tips = nil;
    [self js:@"tips=0"];
    if (self.testMode) { printf("TIPS closed\n"); fflush(stdout); }
}
@end

@implementation ResizeGrip {
    NSPoint start;
    CGFloat startScale;
}
- (void)mouseDown:(NSEvent *)e { start = NSEvent.mouseLocation; startScale = self.owner.scale; self.owner.resizing = YES; }
- (void)mouseDragged:(NSEvent *)e {
    NSPoint p = NSEvent.mouseLocation;
    CGFloat grow = ((p.x - start.x) + (start.y - p.y) * W / H) / 2;   // right and down make it bigger
    [self.owner applyScale:startScale + grow / W save:NO];
}
- (void)mouseUp:(NSEvent *)e { self.owner.resizing = NO; [self.owner applyScale:self.owner.scale save:YES]; }   // then kept on screen
- (void)resetCursorRects {
    NSCursor *c = NSCursor.crosshairCursor;
#if defined(__MAC_15_0) && __MAC_OS_X_VERSION_MAX_ALLOWED >= __MAC_15_0   // the call only exists in the macOS 15 SDK; older tools skip it
    if (@available(macOS 15.0, *)) c = [NSCursor frameResizeCursorFromPosition:NSCursorFrameResizePositionBottomRight inDirections:NSCursorFrameResizeDirectionsAll];
#endif
    [self addCursorRect:self.bounds cursor:c];
}
@end

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc >= 2 && strcmp(argv[1], "--config") == 0) return PrintConfig();
        if (argc >= 2 && strcmp(argv[1], "--login") == 0) return LoginCommand(argc >= 3 ? @(argv[2]) : @"status");
        NSApplication *app = NSApplication.sharedApplication;
        AppDelegate *delegate = [AppDelegate new];
        app.delegate = delegate;
        app.activationPolicy = NSApplicationActivationPolicyAccessory;   // no Dock icon; the menu bar item is the handle
        [app run];
    }
    return 0;
}
