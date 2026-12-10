#import "../core/scene.h"
#import <Cocoa/Cocoa.h>
#import <mach/mach_time.h>
static NSArray *names(void) {
  return @[
    @"Snowfall", @"Evening rain", @"Northern lights", @"Fairy lights",
    @"Follow daylight"
  ];
}
static BOOL selfTest;
static NSUserDefaults *prefs(void) {
  static NSUserDefaults *store;
  if (!store)
    store = selfTest ? [[NSUserDefaults alloc]
                           initWithSuiteName:[@"weather-test-"
                                                 stringByAppendingString:
                                                     NSUUID.UUID.UUIDString]]
                     : NSUserDefaults.standardUserDefaults;
  return store;
}
static NSInteger mode;
static BOOL quiet, gentle, paused;
static double elapsed, deadline, last;
// The focus session must expire even when the computer sleeps.
static double now(void) {
  static mach_timebase_info_data_t timebase;
  if (!timebase.denom)
    mach_timebase_info(&timebase);
  return mach_continuous_time() *
         ((double)timebase.numer / timebase.denom / 1e9);
}
static void stroke(void *ctx, double x, double y, double u, double v,
                   double width, uint32_t c) {
  CGContextRef g = ctx;
  CGContextSetRGBStrokeColor(g, (c >> 16) / 255., ((c >> 8) & 255) / 255.,
                             (c & 255) / 255., .84);
  CGContextSetLineWidth(g, width);
  CGContextBeginPath(g);
  CGContextMoveToPoint(g, x, y);
  CGContextAddLineToPoint(g, u, v);
  CGContextStrokePath(g);
}
@interface Sky : NSView
@property BOOL preview;
@end
@implementation Sky
- (BOOL)isFlipped {
  return YES;
}
- (void)drawRect:(NSRect)r {
  CGContextRef g = NSGraphicsContext.currentContext.CGContext;
  CGContextClearRect(g, r);
  if (_preview) {
    NSGradient *gradient = [[NSGradient alloc]
        initWithStartingColor:[NSColor colorWithCalibratedRed:.06
                                                        green:.14
                                                         blue:.20
                                                        alpha:1]
                  endingColor:[NSColor colorWithCalibratedRed:.15
                                                        green:.27
                                                         blue:.30
                                                        alpha:1]];
    [gradient drawInRect:self.bounds angle:80];
  }
  if (paused)
    return;
  CGContextSetLineCap(g, kCGLineCapRound);
  Frame f = {(int)mode,
             quiet,
             gentle,
             elapsed,
             self.bounds.size.width,
             self.bounds.size.height,
             (int)[[NSCalendar currentCalendar] component:NSCalendarUnitHour
                                                 fromDate:NSDate.date],
             stroke,
             g};
  drawScene(f);
}
@end
@interface Weather : NSObject <NSApplicationDelegate, NSWindowDelegate>
@property(strong) NSWindow *panel;
@property(strong) NSMutableArray *layers;
@property(strong) Sky *preview;
@property(strong) NSPopUpButton *picker;
@property(strong) NSButton *pause, *focus, *shelter, *energy;
@property(strong) NSStatusItem *item;
@property(strong) NSTimer *timer;
@end
@implementation Weather
- (NSTextField *)label:(NSString *)s frame:(NSRect)r size:(int)size {
  NSTextField *l = [[NSTextField alloc] initWithFrame:r];
  l.stringValue = s;
  l.bezeled = NO;
  l.editable = NO;
  l.drawsBackground = NO;
  l.font = [NSFont systemFontOfSize:size];
  [_panel.contentView addSubview:l];
  return l;
}
- (NSButton *)button:(NSString *)s
                   x:(int)x
                   y:(int)y
               width:(int)w
               check:(BOOL)check
              action:(SEL)sel {
  NSButton *b = [[NSButton alloc] initWithFrame:NSMakeRect(x, y, w, 30)];
  b.title = s;
  b.target = self;
  b.action = sel;
  if (check)
    [b setButtonType:NSButtonTypeSwitch];
  else
    b.bezelStyle = NSBezelStyleRounded;
  [_panel.contentView addSubview:b];
  return b;
}
- (void)applicationDidFinishLaunching:(NSNotification *)n {
  NSUserDefaults *d = prefs();
  [d registerDefaults:@{
    @"gentle" : @(
        [[NSWorkspace sharedWorkspace] accessibilityDisplayShouldReduceMotion])
  }];
  mode = [d integerForKey:@"scene"];
  if (mode < 0 || mode > 4)
    mode = 0;
  quiet = [d boolForKey:@"quiet"];
  gentle = [d boolForKey:@"gentle"];
  _layers = [NSMutableArray array];
  _panel = [[NSWindow alloc]
      initWithContentRect:NSMakeRect(0, 0, 440, 380)
                styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable |
                          NSWindowStyleMaskMiniaturizable
                  backing:NSBackingStoreBuffered
                    defer:NO];
  _panel.title = @"Window Weather";
  _panel.releasedWhenClosed = NO;
  [_panel center];
  _panel.delegate = self;
  _preview = [[Sky alloc] initWithFrame:NSMakeRect(0, 230, 440, 150)];
  _preview.preview = YES;
  [_panel.contentView addSubview:_preview];
  [self label:@"Choose your atmosphere"
        frame:NSMakeRect(20, 183, 398, 33)
         size:23];
  _picker = [[NSPopUpButton alloc] initWithFrame:NSMakeRect(19, 148, 400, 30)
                                       pullsDown:NO];
  [_picker addItemsWithTitles:names()];
  [_picker selectItemAtIndex:mode];
  _picker.target = self;
  _picker.action = @selector(settings:);
  [_panel.contentView addSubview:_picker];
  _shelter = [self button:@"Keep the center clear for reading"
                        x:21
                        y:112
                    width:396
                    check:YES
                   action:@selector(settings:)];
  _shelter.state = quiet;
  _energy = [self button:@"Gentle motion"
                       x:21
                       y:82
                   width:395
                   check:YES
                  action:@selector(settings:)];
  _energy.state = gentle;
  _pause = [self button:@"Pause effects"
                      x:17
                      y:28
                  width:126
                  check:NO
                 action:@selector(toggle:)];
  _focus = [self button:@"Set 25-minute timer"
                      x:147
                      y:28
                  width:195
                  check:NO
                 action:@selector(focus:)];
  [self button:@"Quit" x:348 y:28 width:72 check:NO action:@selector(quit:)];
  _item = [[NSStatusBar systemStatusBar]
      statusItemWithLength:NSVariableStatusItemLength];
  _item.button.title = @"☁";
  _item.button.toolTip = @"Window Weather";
  NSMenu *menu = [NSMenu new];
  for (NSArray *spec in @[
         @[ @"Window Weather…", @"show:" ], @[ @"Pause / resume", @"toggle:" ],
         @[ @"Quit Window Weather", @"quit:" ]
       ]) {
    NSMenuItem *i = [menu addItemWithTitle:spec[0]
                                    action:NSSelectorFromString(spec[1])
                             keyEquivalent:@""];
    i.target = self;
  }
  _item.menu = menu;
  [NSNotificationCenter.defaultCenter
      addObserver:self
         selector:@selector(screens:)
             name:NSApplicationDidChangeScreenParametersNotification
           object:nil];
  [self screens:nil];
  [self show:nil];
  [self schedule];
  if (selfTest)
    [self performSelector:@selector(smoke) withObject:nil afterDelay:.35];
}
// LaunchServices sends the same reopen event when Finder opens a running app.
- (BOOL)testReopenPanel {
  if (!getenv("WEATHER_TEST_FINDER_REOPEN")) {
    [self applicationShouldHandleReopen:NSApp hasVisibleWindows:YES];
  } else {
    NSTask *open = [NSTask new];
    open.launchPath = @"/usr/bin/open";
    open.arguments = @[ NSBundle.mainBundle.bundlePath ];
    [open launch];
  }
  NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:5];
  while ((_panel.miniaturized || !_panel.visible) &&
         limit.timeIntervalSinceNow > 0) {
    NSEvent *event =
        [NSApp nextEventMatchingMask:NSEventMaskAny
                           untilDate:[NSDate dateWithTimeIntervalSinceNow:.02]
                              inMode:NSDefaultRunLoopMode
                             dequeue:YES];
    if (event)
      [NSApp sendEvent:event];
  }
  return !_panel.miniaturized && _panel.visible;
}
- (void)smoke {
#define CHECK(x)                                                               \
  do {                                                                         \
    if (!(x)) {                                                                \
      fprintf(stderr, "Failed check at %d\n", __LINE__);                       \
      exit(2);                                                                 \
    }                                                                          \
  } while (0)
  CHECK(_panel.visible && _layers.count == NSScreen.screens.count &&
        _layers.count > 0);
  for (NSWindow *w in _layers) {
    CHECK(w.visible && w.ignoresMouseEvents && !w.opaque);
  }
  for (int i = 0; i < 5; i++) {
    [_picker selectItemAtIndex:i];
    [self settings:nil];
    CHECK(mode == i && [prefs() integerForKey:@"scene"] == i);
  }
  [_picker selectItemAtIndex:AURORA];
  _shelter.state = 1;
  _energy.state = 1;
  [self settings:nil];
  CHECK(quiet && gentle);
  [self focus:nil];
  CHECK(deadline > now() + 1498);
  deadline = now() - .1;
  [self tick:nil];
  CHECK(paused && !_timer);
  for (NSWindow *w in _layers) {
    CHECK(!w.visible);
  }
  [self toggle:nil];
  CHECK(!paused && _timer);
  [self focus:nil];
  [self focus:nil];
  CHECK(!deadline);
  [self screens:nil];
  CHECK(_layers.count == NSScreen.screens.count);
  [_panel close];
  CHECK(!_panel.visible);
  CHECK([self testReopenPanel]);
  [_panel miniaturize:nil];
  NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:2];
  while (!_panel.miniaturized && [limit timeIntervalSinceNow] > 0)
    [[NSRunLoop currentRunLoop]
        runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.02]];
  CHECK(_panel.miniaturized);
  CHECK([self testReopenPanel]);
  [self applicationDidResignActive:
            [NSNotification
                notificationWithName:NSApplicationDidResignActiveNotification
                              object:NSApp]];
  CHECK(_panel.level == NSNormalWindowLevel);
  [self applicationDidBecomeActive:
            [NSNotification
                notificationWithName:NSApplicationDidBecomeActiveNotification
                              object:NSApp]];
  CHECK(_panel.level > NSFloatingWindowLevel);
  [_panel.contentView displayIfNeeded];
  const char *path = getenv("WEATHER_PREVIEW");
  if (path) {
    NSView *v = _panel.contentView;
    NSBitmapImageRep *bmp = [v bitmapImageRepForCachingDisplayInRect:v.bounds];
    [v cacheDisplayInRect:v.bounds toBitmapImageRep:bmp];
    CHECK([[bmp representationUsingType:NSBitmapImageFileTypePNG properties:@{}]
        writeToFile:[NSString stringWithUTF8String:path]
         atomically:YES]);
  }
  puts("Mac controls, scenes, settings, timer expiry, pause/resume, display "
       "refresh, close/reopen, minimize/reopen and window levels passed.");
  exit(0);
}
- (void)schedule {
  [_timer invalidate];
  _timer = nil;
  last = now();
  if (paused)
    return;
  _timer = [NSTimer timerWithTimeInterval:gentle ? 1. / 12 : 1. / 25
                                   target:self
                                 selector:@selector(tick:)
                                 userInfo:nil
                                  repeats:YES];
  [[NSRunLoop mainRunLoop] addTimer:_timer forMode:NSRunLoopCommonModes];
}
- (void)screens:(id)s {
  for (NSWindow *w in _layers)
    [w orderOut:nil];
  [_layers removeAllObjects];
  for (NSScreen *sc in NSScreen.screens) {
    NSWindow *w =
        [[NSWindow alloc] initWithContentRect:sc.frame
                                    styleMask:NSWindowStyleMaskBorderless
                                      backing:NSBackingStoreBuffered
                                        defer:NO];
    w.opaque = NO;
    w.backgroundColor = NSColor.clearColor;
    w.hasShadow = NO;
    w.ignoresMouseEvents = YES;
    w.level = NSFloatingWindowLevel;
    w.collectionBehavior = NSWindowCollectionBehaviorCanJoinAllSpaces |
                           NSWindowCollectionBehaviorFullScreenAuxiliary |
                           NSWindowCollectionBehaviorIgnoresCycle;
    w.contentView =
        [[Sky alloc] initWithFrame:NSMakeRect(0, 0, sc.frame.size.width,
                                              sc.frame.size.height)];
    [_layers addObject:w];
    if (!paused)
      [w orderFrontRegardless];
  }
  _panel.level = NSApp.active ? NSFloatingWindowLevel + 1 : NSNormalWindowLevel;
}
- (void)applicationDidBecomeActive:(NSNotification *)notification {
  _panel.level = NSFloatingWindowLevel + 1;
}
- (void)applicationDidResignActive:(NSNotification *)notification {
  _panel.level = NSNormalWindowLevel;
}
- (BOOL)applicationShouldHandleReopen:(NSApplication *)sender
                    hasVisibleWindows:(BOOL)visible {
  // Transparent weather overlays can keep hasVisibleWindows true after close.
  [self show:nil];
  return NO;
}
- (void)show:(id)s {
  if (_panel.miniaturized)
    [_panel deminiaturize:nil];
  [NSApp activateIgnoringOtherApps:YES];
  [_panel makeKeyAndOrderFront:nil];
}
- (void)quit:(id)s {
  [NSApp terminate:nil];
}
- (void)settings:(id)s {
  mode = _picker.indexOfSelectedItem;
  quiet = (_shelter.state == 1);
  gentle = (_energy.state == 1);
  NSUserDefaults *d = prefs();
  [d setInteger:mode forKey:@"scene"];
  [d setBool:quiet forKey:@"quiet"];
  [d setBool:gentle forKey:@"gentle"];
  [_preview setNeedsDisplay:YES];
  [self schedule];
}
- (void)toggle:(id)s {
  paused = !paused;
  deadline = 0;
  _focus.title = @"Set 25-minute timer";
  _pause.title = paused ? @"Resume effects" : @"Pause effects";
  for (NSWindow *w in _layers) {
    if (paused)
      [w orderOut:nil];
    else
      [w orderFrontRegardless];
  }
  [_preview setNeedsDisplay:YES];
  [self schedule];
}
- (void)focus:(id)s {
  if (paused)
    [self toggle:nil];
  deadline = deadline ? 0 : now() + 1500;
  _focus.title = deadline ? @"Cancel timer · 25 min" : @"Set 25-minute timer";
}
- (void)tick:(id)s {
  double t = now();
  elapsed += fmin(.2, t - last);
  last = t;
  if (deadline) {
    if (t >= deadline) {
      [self toggle:nil];
      return;
    }
    NSString *title =
        [NSString stringWithFormat:@"Cancel timer · %d min",
                                   (int)ceil((deadline - t) / 60)];
    if (![_focus.title isEqualToString:title])
      _focus.title = title;
  }
  if (_panel.visible)
    [_preview setNeedsDisplay:YES];
  for (NSWindow *w in _layers)
    [w.contentView setNeedsDisplay:YES];
}
@end
int main(int argc, const char **argv) {
  @autoreleasepool {
    selfTest = (argc == 2 && strcmp(argv[1], "--self-test") == 0);
    [NSApplication sharedApplication];
    __attribute__((objc_precise_lifetime)) Weather *app = [Weather new];
    NSApp.delegate = app;
    [NSApp setActivationPolicy:NSApplicationActivationPolicyAccessory];
    [NSApp run];
  }
  return 0;
}
