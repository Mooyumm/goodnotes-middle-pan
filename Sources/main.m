#import <Cocoa/Cocoa.h>
#import <ApplicationServices/ApplicationServices.h>

static NSString * const GMGoodnotesBundleIdentifier = @"com.goodnotesapp.x";
static NSString * const GMSensitivityKey = @"panSensitivity";
static NSString * const GMReverseDirectionKey = @"reverseDirection";
static NSString * const GMEnabledKey = @"panEnabled";

static int32_t GMScaledDelta(int64_t value, double sensitivity, BOOL reversed) {
    double direction = reversed ? -1.0 : 1.0;
    double scaled = round((double)value * sensitivity * direction);
    if (scaled > INT32_MAX) return INT32_MAX;
    if (scaled < INT32_MIN) return INT32_MIN;
    return (int32_t)scaled;
}

@interface GMMiddlePanController : NSObject
@property(nonatomic) BOOL enabled;
@property(nonatomic) double sensitivity;
@property(nonatomic) BOOL reverseDirection;
@property(nonatomic, readonly) BOOL goodnotesFrontmost;
- (void)start;
- (void)stop;
- (void)requestAccessibilityPermission;
- (void)openAccessibilitySettings;
@end

@interface GMMiddlePanController () {
    CFMachPortRef _eventTap;
    CFRunLoopSourceRef _runLoopSource;
    NSTimer *_permissionTimer;
    BOOL _dragging;
    BOOL _goodnotesFrontmost;
}
@end

static CGEventRef GMEventTapCallback(
    CGEventTapProxy proxy,
    CGEventType type,
    CGEventRef event,
    void *userInfo
);

@implementation GMMiddlePanController

- (BOOL)enabled {
    id stored = [[NSUserDefaults standardUserDefaults] objectForKey:GMEnabledKey];
    return stored == nil ? YES : [stored boolValue];
}

- (void)setEnabled:(BOOL)enabled {
    [[NSUserDefaults standardUserDefaults] setBool:enabled forKey:GMEnabledKey];
    if (!enabled) _dragging = NO;
}

- (double)sensitivity {
    double stored = [[NSUserDefaults standardUserDefaults] doubleForKey:GMSensitivityKey];
    return stored > 0 ? stored : 1.0;
}

- (void)setSensitivity:(double)sensitivity {
    [[NSUserDefaults standardUserDefaults] setDouble:sensitivity forKey:GMSensitivityKey];
}

- (BOOL)reverseDirection {
    return [[NSUserDefaults standardUserDefaults] boolForKey:GMReverseDirectionKey];
}

- (void)setReverseDirection:(BOOL)reverseDirection {
    [[NSUserDefaults standardUserDefaults] setBool:reverseDirection
                                            forKey:GMReverseDirectionKey];
}

- (BOOL)goodnotesFrontmost {
    return _goodnotesFrontmost;
}

- (void)start {
    [self updateFrontmostApplication];
    [[[NSWorkspace sharedWorkspace] notificationCenter]
        addObserver:self
        selector:@selector(frontmostApplicationChanged:)
        name:NSWorkspaceDidActivateApplicationNotification
        object:nil];

    if ([self hasAccessibilityPermissionWithPrompt:YES]) {
        [self installEventTap];
    } else {
        [self startPermissionPolling];
    }
}

- (void)stop {
    [_permissionTimer invalidate];
    _permissionTimer = nil;
    if (_runLoopSource != NULL) {
        CFRunLoopRemoveSource(CFRunLoopGetMain(), _runLoopSource, kCFRunLoopCommonModes);
        CFRelease(_runLoopSource);
        _runLoopSource = NULL;
    }
    if (_eventTap != NULL) {
        CFRelease(_eventTap);
        _eventTap = NULL;
    }
    [[[NSWorkspace sharedWorkspace] notificationCenter] removeObserver:self];
}

- (void)dealloc {
    [self stop];
}

- (void)requestAccessibilityPermission {
    [self hasAccessibilityPermissionWithPrompt:YES];
    [self openAccessibilitySettings];
    if (_eventTap == NULL) [self startPermissionPolling];
}

- (void)openAccessibilitySettings {
    NSURL *url = [NSURL URLWithString:
        @"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"];
    if (url != nil) [[NSWorkspace sharedWorkspace] openURL:url];
}

- (BOOL)hasAccessibilityPermissionWithPrompt:(BOOL)prompt {
    NSDictionary *options = @{
        (__bridge NSString *)kAXTrustedCheckOptionPrompt: @(prompt)
    };
    return AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)options);
}

- (void)startPermissionPolling {
    if (_permissionTimer != nil) return;
    __weak typeof(self) weakSelf = self;
    _permissionTimer = [NSTimer scheduledTimerWithTimeInterval:1.0
                                                       repeats:YES
                                                         block:^(NSTimer *timer) {
        typeof(self) self = weakSelf;
        if (self == nil) {
            [timer invalidate];
            return;
        }
        if ([self hasAccessibilityPermissionWithPrompt:NO]) {
            [timer invalidate];
            self->_permissionTimer = nil;
            [self installEventTap];
        }
    }];
}

- (void)installEventTap {
    if (_eventTap != NULL) return;

    CGEventMask mask =
        CGEventMaskBit(kCGEventOtherMouseDown) |
        CGEventMaskBit(kCGEventOtherMouseDragged) |
        CGEventMaskBit(kCGEventOtherMouseUp);

    _eventTap = CGEventTapCreate(
        kCGSessionEventTap,
        kCGHeadInsertEventTap,
        kCGEventTapOptionDefault,
        mask,
        GMEventTapCallback,
        (__bridge void *)self
    );
    if (_eventTap == NULL) {
        [self startPermissionPolling];
        return;
    }

    _runLoopSource = CFMachPortCreateRunLoopSource(
        kCFAllocatorDefault,
        _eventTap,
        0
    );
    CFRunLoopAddSource(CFRunLoopGetMain(), _runLoopSource, kCFRunLoopCommonModes);
    CGEventTapEnable(_eventTap, true);
}

- (CGEventRef)handleEventOfType:(CGEventType)type event:(CGEventRef)event {
    if (type == kCGEventTapDisabledByTimeout ||
        type == kCGEventTapDisabledByUserInput) {
        if (_eventTap != NULL) CGEventTapEnable(_eventTap, true);
        return event;
    }

    int64_t button = CGEventGetIntegerValueField(event, kCGMouseEventButtonNumber);
    if (button != kCGMouseButtonCenter) return event;

    switch (type) {
        case kCGEventOtherMouseDown:
            if (!self.enabled || !_goodnotesFrontmost) return event;
            _dragging = YES;
            return NULL;

        case kCGEventOtherMouseDragged:
            if (!_dragging) return event;
            [self postScrollWithDeltaX:
                CGEventGetIntegerValueField(event, kCGMouseEventDeltaX)
                deltaY:CGEventGetIntegerValueField(event, kCGMouseEventDeltaY)];
            return NULL;

        case kCGEventOtherMouseUp:
            if (!_dragging) return event;
            _dragging = NO;
            return NULL;

        default:
            return event;
    }
}

- (void)postScrollWithDeltaX:(int64_t)deltaX deltaY:(int64_t)deltaY {
    int32_t horizontal = GMScaledDelta(
        deltaX,
        self.sensitivity,
        self.reverseDirection
    );
    int32_t vertical = GMScaledDelta(
        deltaY,
        self.sensitivity,
        self.reverseDirection
    );
    if (horizontal == 0 && vertical == 0) return;

    CGEventRef scrollEvent = CGEventCreateScrollWheelEvent(
        NULL,
        kCGScrollEventUnitPixel,
        2,
        vertical,
        horizontal
    );
    if (scrollEvent == NULL) return;
    CGEventSetIntegerValueField(scrollEvent, kCGScrollWheelEventIsContinuous, 1);
    CGEventPost(kCGHIDEventTap, scrollEvent);
    CFRelease(scrollEvent);
}

- (void)frontmostApplicationChanged:(NSNotification *)notification {
    NSRunningApplication *application =
        notification.userInfo[NSWorkspaceApplicationKey];
    if (application != nil) {
        _goodnotesFrontmost =
            [application.bundleIdentifier isEqualToString:GMGoodnotesBundleIdentifier];
    } else {
        [self updateFrontmostApplication];
    }
}

- (void)updateFrontmostApplication {
    NSString *bundleID =
        [NSWorkspace sharedWorkspace].frontmostApplication.bundleIdentifier;
    _goodnotesFrontmost = [bundleID isEqualToString:GMGoodnotesBundleIdentifier];
}

@end

static CGEventRef GMEventTapCallback(
    CGEventTapProxy proxy,
    CGEventType type,
    CGEventRef event,
    void *userInfo
) {
    GMMiddlePanController *controller =
        (__bridge GMMiddlePanController *)userInfo;
    return [controller handleEventOfType:type event:event];
}

@interface GMAppDelegate : NSObject <NSApplicationDelegate>
@end

@implementation GMAppDelegate {
    GMMiddlePanController *_panController;
    NSStatusItem *_statusItem;
    NSMenuItem *_enabledItem;
    NSMenuItem *_reverseItem;
    NSArray<NSMenuItem *> *_sensitivityItems;
}

- (void)applicationDidFinishLaunching:(NSNotification *)notification {
    _panController = [[GMMiddlePanController alloc] init];
    [self configureStatusItem];
    [_panController start];
    [self refreshMenuState];
}

- (void)applicationWillTerminate:(NSNotification *)notification {
    [_panController stop];
}

- (void)configureStatusItem {
    _statusItem = [[NSStatusBar systemStatusBar]
        statusItemWithLength:NSSquareStatusItemLength];
    _statusItem.button.image =
        [NSImage imageWithSystemSymbolName:@"hand.draw.fill"
                 accessibilityDescription:@"Goodnotes 中键平移"];
    _statusItem.button.toolTip = @"Goodnotes 中键平移";

    NSMenu *menu = [[NSMenu alloc] init];
    _enabledItem = [[NSMenuItem alloc] initWithTitle:@"启用中键平移"
                                              action:@selector(toggleEnabled)
                                       keyEquivalent:@""];
    _enabledItem.target = self;
    [menu addItem:_enabledItem];

    NSMenu *sensitivityMenu = [[NSMenu alloc] initWithTitle:@"拖动速度"];
    NSArray<NSArray *> *choices = @[
        @[@"慢速（0.5×）", @0.5],
        @[@"标准（1.0×）", @1.0],
        @[@"快速（1.5×）", @1.5],
        @[@"很快（2.0×）", @2.0]
    ];
    NSMutableArray<NSMenuItem *> *items = [NSMutableArray array];
    for (NSArray *choice in choices) {
        NSMenuItem *item =
            [[NSMenuItem alloc] initWithTitle:choice[0]
                                       action:@selector(changeSensitivity:)
                                keyEquivalent:@""];
        item.target = self;
        item.representedObject = choice[1];
        [sensitivityMenu addItem:item];
        [items addObject:item];
    }
    _sensitivityItems = [items copy];
    NSMenuItem *sensitivityRoot =
        [[NSMenuItem alloc] initWithTitle:@"拖动速度" action:nil keyEquivalent:@""];
    sensitivityRoot.submenu = sensitivityMenu;
    [menu addItem:sensitivityRoot];

    _reverseItem = [[NSMenuItem alloc] initWithTitle:@"反转拖动方向"
                                              action:@selector(toggleReverseDirection)
                                       keyEquivalent:@""];
    _reverseItem.target = self;
    [menu addItem:_reverseItem];

    [menu addItem:[NSMenuItem separatorItem]];

    NSMenuItem *permissionItem =
        [[NSMenuItem alloc] initWithTitle:@"打开辅助功能权限…"
                                   action:@selector(openAccessibilitySettings)
                            keyEquivalent:@""];
    permissionItem.target = self;
    [menu addItem:permissionItem];

    NSMenuItem *helpItem = [[NSMenuItem alloc] initWithTitle:@"使用说明"
                                                      action:@selector(showHelp)
                                               keyEquivalent:@""];
    helpItem.target = self;
    [menu addItem:helpItem];

    [menu addItem:[NSMenuItem separatorItem]];

    NSMenuItem *quitItem = [[NSMenuItem alloc] initWithTitle:@"退出"
                                                      action:@selector(quit)
                                               keyEquivalent:@"q"];
    quitItem.target = self;
    [menu addItem:quitItem];
    _statusItem.menu = menu;
}

- (void)refreshMenuState {
    _enabledItem.state = _panController.enabled ? NSControlStateValueOn
                                                : NSControlStateValueOff;
    _reverseItem.state = _panController.reverseDirection ? NSControlStateValueOn
                                                         : NSControlStateValueOff;
    for (NSMenuItem *item in _sensitivityItems) {
        double value = [item.representedObject doubleValue];
        item.state = fabs(value - _panController.sensitivity) < 0.001
            ? NSControlStateValueOn
            : NSControlStateValueOff;
    }
}

- (void)toggleEnabled {
    _panController.enabled = !_panController.enabled;
    [self refreshMenuState];
}

- (void)changeSensitivity:(NSMenuItem *)sender {
    _panController.sensitivity = [sender.representedObject doubleValue];
    [self refreshMenuState];
}

- (void)toggleReverseDirection {
    _panController.reverseDirection = !_panController.reverseDirection;
    [self refreshMenuState];
}

- (void)openAccessibilitySettings {
    [_panController requestAccessibilityPermission];
}

- (void)showHelp {
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"Goodnotes 中键平移";
    alert.informativeText =
        @"1. 在“系统设置 → 隐私与安全性 → 辅助功能”中允许本工具。\n"
         "2. 打开 Goodnotes，把鼠标移到画布上。\n"
         "3. 按住鼠标中键并拖动，即可平移画布。\n\n"
         "如果画布移动方向与手势相反，请在菜单栏中勾选“反转拖动方向”。\n"
         "本工具只会在 Goodnotes 位于前台时接管鼠标中键。";
    alert.alertStyle = NSAlertStyleInformational;
    [alert addButtonWithTitle:@"知道了"];
    [alert addButtonWithTitle:@"打开权限设置"];
    if ([alert runModal] == NSAlertSecondButtonReturn) {
        [_panController requestAccessibilityPermission];
    }
}

- (void)quit {
    [NSApp terminate:nil];
}

@end

static void GMRunSelfTest(void) {
    NSCAssert(GMScaledDelta(10, 1.0, NO) == 10, @"1× scaling failed");
    NSCAssert(GMScaledDelta(-8, 1.5, NO) == -12, @"1.5× scaling failed");
    NSCAssert(GMScaledDelta(6, 0.5, YES) == -3, @"reverse scaling failed");
    puts("Self-test passed");
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc > 1 && strcmp(argv[1], "--self-test") == 0) {
            GMRunSelfTest();
            return EXIT_SUCCESS;
        }

        NSApplication *application = [NSApplication sharedApplication];
        GMAppDelegate *delegate = [[GMAppDelegate alloc] init];
        application.delegate = delegate;
        [application setActivationPolicy:NSApplicationActivationPolicyAccessory];
        [application run];
    }
    return EXIT_SUCCESS;
}
