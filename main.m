// Study Timer: a tiny always-on-top Pomodoro widget plus a menu bar item showing the countdown.
// The look and the timer logic live in index.html + timer.js (bundled as resources). Build: ./build.sh
// Command line: StudyTimer --config | --login on|off|status
// (Objective-C on purpose: it builds with only the Command Line Tools, no Xcode or Swift toolchain needed.)
#import <Cocoa/Cocoa.h>
#import <WebKit/WebKit.h>
#import <ServiceManagement/ServiceManagement.h>

static const CGFloat W = 204, H = 276;          // the widget at 100%, in points
static const CGFloat HC = 235;                  // compact height: below COMPACT the label and focus-length row are hidden
static const CGFloat MIN_SCALE = 0.6, MAX_SCALE = 1.4, COMPACT = 0.8;

// The study log folder comes from Info.plist (build.sh writes it from local.conf or its default).
static NSString *LogDir(void) {
    NSString *d = [NSBundle.mainBundle objectForInfoDictionaryKey:@"StudyTimerLogDir"];
    if (![d isKindOfClass:NSString.class] || d.length == 0) d = @"~/Library/Application Support/StudyTimer";
    return d.stringByExpandingTildeInPath;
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

@interface Panel : NSPanel @end
@implementation Panel
- (BOOL)canBecomeKeyWindow { return YES; }
@end

@interface AppDelegate : NSObject <NSApplicationDelegate, WKScriptMessageHandler, NSMenuDelegate>
@property (strong) Panel *panel;
@property (strong) WKWebView *web;
@property (strong) NSStatusItem *item;
@property (strong) NSDictionary *status;
@property (strong) NSString *logPath;
@property (nonatomic) BOOL hidden;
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

    // The study log: one JSON line per stretch of focus. Test runs write to a temp file instead.
    if (self.testMode) self.logPath = [NSTemporaryDirectory() stringByAppendingPathComponent:@"study-timer-test-log.jsonl"];
    else {
        [NSFileManager.defaultManager createDirectoryAtPath:LogDir() withIntermediateDirectories:YES attributes:nil error:nil];
        self.logPath = [LogDir() stringByAppendingPathComponent:@"study-log.jsonl"];
    }

    NSRect screen = NSScreen.mainScreen ? NSScreen.mainScreen.visibleFrame : NSMakeRect(0, 0, 1440, 900);
    NSString *saved = [NSUserDefaults.standardUserDefaults stringForKey:@"origin"];
    double savedScale = [NSUserDefaults.standardUserDefaults doubleForKey:@"scale"];
    _scale = savedScale > 0 ? MAX(MIN_SCALE, MIN(MAX_SCALE, savedScale)) : 1;
    NSPoint origin = saved ? NSPointFromString(saved) : NSMakePoint(NSMaxX(screen) - W - 14, NSMinY(screen) + 14);
    self.panel = [[Panel alloc] initWithContentRect:NSMakeRect(origin.x, origin.y, W, H)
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
    self.web = [[WKWebView alloc] initWithFrame:NSMakeRect(0, 0, W, H) configuration:config];
    [self.web setValue:@NO forKey:@"drawsBackground"];
    self.web.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;

    NSView *root = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, W, H)];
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
    [self.web loadFileURL:url allowingReadAccessToURL:res];
    __weak typeof(self) weakSelf = self;
    [self applyScale:_scale save:NO];
    [self.panel orderFrontRegardless];

    // Keep the timer exact when the Mac is idle (no App Nap), but let the Mac sleep; after a sleep the page is told so the gap isn't counted.
    self.activity = [NSProcessInfo.processInfo beginActivityWithOptions:NSActivityUserInitiatedAllowingIdleSystemSleep reason:@"study timer"];
    NSNotificationCenter *wc = NSWorkspace.sharedWorkspace.notificationCenter;
    [wc addObserverForName:NSWorkspaceDidWakeNotification object:nil queue:nil usingBlock:^(NSNotification *note) { [weakSelf js:@"wake"]; }];
    // Animations pause while the displays sleep (and while the widget is hidden, see setHidden:).
    [wc addObserverForName:NSWorkspaceScreensDidSleepNotification object:nil queue:nil usingBlock:^(NSNotification *note) { [weakSelf js:@"asleep=1"]; }];
    [wc addObserverForName:NSWorkspaceScreensDidWakeNotification object:nil queue:nil usingBlock:^(NSNotification *note) { [weakSelf js:@"asleep=0"]; }];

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

    [NSNotificationCenter.defaultCenter addObserverForName:NSWindowDidMoveNotification object:self.panel queue:nil
        usingBlock:^(NSNotification *note) {
            [NSUserDefaults.standardUserDefaults setObject:NSStringFromPoint(weakSelf.panel.frame.origin) forKey:@"origin"];
        }];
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
    void (^quit)(void) = ^{ if (weakSelf.flushed) return; weakSelf.flushed = YES; [NSApp terminate:nil]; };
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

// Scales the whole widget: the window keeps its top-left corner, the page zooms, and small sizes go compact.
- (void)applyScale:(CGFloat)s save:(BOOL)save {
    s = MAX(MIN_SCALE, MIN(MAX_SCALE, round(s * 100) / 100));
    BOOL compact = s < COMPACT;
    CGFloat w = round(W * s), h = round((compact ? HC : H) * s);
    NSRect f = self.panel.frame;
    [self.panel setFrame:NSMakeRect(f.origin.x, NSMaxY(f) - h, w, h) display:YES];
    self.web.frame = NSMakeRect(0, 0, w, h);
    self.web.pageZoom = s;
    self.strip.frame = NSMakeRect(0, h - 27 * s, 92 * s, 22 * s);
    self.grip.frame = NSMakeRect(w - 22 * s, 0, 22 * s, 22 * s);
    [self.panel invalidateCursorRectsForView:self.strip];
    [self.panel invalidateCursorRectsForView:self.grip];
    [self js:compact ? @"compact=1" : @"compact=0"];
    _scale = s;
    if (save) [NSUserDefaults.standardUserDefaults setDouble:s forKey:@"scale"];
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

- (void)appendLog:(NSString *)line {
    NSString *l = [line stringByAppendingString:@"\n"];
    NSFileHandle *f = [NSFileHandle fileHandleForWritingAtPath:self.logPath];
    if (!f) { [l writeToFile:self.logPath atomically:YES encoding:NSUTF8StringEncoding error:nil]; return; }
    [f seekToEndOfFile];
    [f writeData:[l dataUsingEncoding:NSUTF8StringEncoding]];
    [f closeFile];
}

- (void)userContentController:(WKUserContentController *)c didReceiveScriptMessage:(WKScriptMessage *)m {
    NSString *msg = [m.body isKindOfClass:NSString.class] ? m.body : @"";
    if ([msg isEqualToString:@"hide"]) [self setHidden:YES];
    else if ([msg isEqualToString:@"chime-focus-done"]) [[NSSound soundNamed:@"Glass"] play];
    else if ([msg isEqualToString:@"chime-break-done"]) [[NSSound soundNamed:@"Hero"] play];
    else if ([msg hasPrefix:@"log:"]) [self appendLog:[msg substringFromIndex:4]];
    else if ([msg hasPrefix:@"error:"] && self.testMode) { printf("ERROR %s\n", [msg substringFromIndex:6].UTF8String); fflush(stdout); }
    else if ([msg hasPrefix:@"check:"] && self.testMode) { printf("CHECK %s\n", [msg substringFromIndex:6].UTF8String); fflush(stdout); }
    else if ([msg hasPrefix:@"check-done:"] && self.testMode) {
        int problems = [[msg substringFromIndex:11] intValue];
        printf("CHECK_DONE %d\n", problems); fflush(stdout);
        if ([NSProcessInfo.processInfo.environment[@"STUDY_TIMER_CHECK_EXIT"] isEqualToString:@"1"]) exit(problems ? 1 : 0);
    }
    else if ([msg hasPrefix:@"status:"]) {
        NSData *d = [[msg substringFromIndex:7] dataUsingEncoding:NSUTF8StringEncoding];
        NSDictionary *s = [NSJSONSerialization JSONObjectWithData:d options:0 error:nil];
        if (![s isKindOfClass:NSDictionary.class]) return;
        self.status = s;
        if (self.testMode) { printf("STATUS %s\n", [msg substringFromIndex:7].UTF8String); fflush(stdout); }
        NSString *phase = s[@"phase"];
        BOOL running = [s[@"running"] boolValue];
        NSString *icon = !running ? @"pause.fill" : [phase isEqualToString:@"break"] ? @"moon.zzz.fill" : @"flame.fill";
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
    NSDictionary *s = self.status ?: @{};
    NSString *phase = s[@"phase"] ?: @"focus";
    BOOL running = [s[@"running"] boolValue];
    NSString *name = [phase isEqualToString:@"break"] ? @"Break" : [phase isEqualToString:@"over"] ? @"Overtime" : @"Focus";
    NSMenuItem *h = [m addItemWithTitle:[NSString stringWithFormat:@"%@ %@%@", name, s[@"time"] ?: @"", running ? @"" : @" (paused)"] action:nil keyEquivalent:@""];
    h.enabled = NO;
    NSMenuItem *t = [m addItemWithTitle:[NSString stringWithFormat:@"Today: %@ focused, %@ sessions", s[@"today"] ?: @"0m", s[@"done"] ?: @0] action:nil keyEquivalent:@""];
    t.enabled = NO;
    [m addItem:NSMenuItem.separatorItem];
    [self add:m title:running ? @"Pause" : @"Resume" action:@selector(doPlay)];
    [self add:m title:[phase isEqualToString:@"focus"] ? @"Skip to Break" : [phase isEqualToString:@"over"] ? @"Stop Overtime, Start Break" : @"Skip to Focus" action:@selector(doSkip)];
    if ([phase isEqualToString:@"break"]) [self add:m title:@"Still Working: Keep Going" action:@selector(doKeep)];
    [m addItem:NSMenuItem.separatorItem];

    // Pokemon sets: which ones show up. Weekly Mix brings a new cast every Monday.
    NSArray *sets = [s[@"sets"] isKindOfClass:NSArray.class] ? s[@"sets"] : @[];
    if (sets.count) {
        NSMenuItem *pk = [m addItemWithTitle:@"Pokemon" action:nil keyEquivalent:@""];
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
    for (NSArray *p in @[@[@"Small", @0.7], @[@"Medium", @1.0], @[@"Large", @1.25]]) {
        NSMenuItem *i = [self add:sizes title:p[0] action:@selector(doSize:)];
        i.representedObject = p[1];
        i.state = fabs(self.scale - [p[1] doubleValue]) < 0.03 ? NSControlStateValueOn : NSControlStateValueOff;
    }
    [sizes addItem:NSMenuItem.separatorItem];
    NSMenuItem *tip = [sizes addItemWithTitle:@"Or drag the widget's bottom-right corner" action:nil keyEquivalent:@""];
    tip.enabled = NO;
    size.submenu = sizes;
    NSMenuItem *calm = [self add:m title:@"Calm Scenery" action:@selector(doCalm)];
    calm.state = [s[@"calm"] boolValue] ? NSControlStateValueOn : NSControlStateValueOff;
    [self add:m title:self.hidden ? @"Show Widget" : @"Hide Widget" action:@selector(doToggle)];
    NSMenuItem *login = [self add:m title:@"Open at Login" action:@selector(doLogin)];
    login.state = SMAppService.mainAppService.status == SMAppServiceStatusEnabled ? NSControlStateValueOn : NSControlStateValueOff;
    [self add:m title:@"Open Study Log" action:@selector(doLog)];
    [m addItem:NSMenuItem.separatorItem];
    [self add:m title:@"Quit Study Timer" action:@selector(doQuit)];
}
- (void)doPlay { [self js:@"play"]; }
- (void)doSkip { [self js:@"skip"]; }
- (void)doKeep { [self js:@"keep"]; }
- (void)doSet:(NSMenuItem *)i { [self js:[@"set=" stringByAppendingString:i.representedObject]]; }
- (void)doShuffle { [self js:@"shuffle"]; }
- (void)doCalm { [self js:@"calm"]; }
- (void)doSize:(NSMenuItem *)i { [self applyScale:[i.representedObject doubleValue] save:YES]; }
- (void)doToggle { [self setHidden:!self.hidden]; }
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
@end

@implementation ResizeGrip {
    NSPoint start;
    CGFloat startScale;
}
- (void)mouseDown:(NSEvent *)e { start = NSEvent.mouseLocation; startScale = self.owner.scale; }
- (void)mouseDragged:(NSEvent *)e {
    NSPoint p = NSEvent.mouseLocation;
    CGFloat grow = ((p.x - start.x) + (start.y - p.y) * W / H) / 2;   // right and down make it bigger
    [self.owner applyScale:startScale + grow / W save:NO];
}
- (void)mouseUp:(NSEvent *)e { [self.owner applyScale:self.owner.scale save:YES]; }
- (void)resetCursorRects {
    NSCursor *c = NSCursor.crosshairCursor;
    if (@available(macOS 15.0, *)) c = [NSCursor frameResizeCursorFromPosition:NSCursorFrameResizePositionBottomRight inDirections:NSCursorFrameResizeDirectionsAll];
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
