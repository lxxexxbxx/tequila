// Wine 프로세스에 끼워 넣는(DYLD_INSERT_LIBRARIES) 작은 라이브러리: Dock 아이콘 없이(액세서리 앱으로) 뜨게 하고,
// 맥 창은 보이지 않게 둔다. Tequila의 Windows 화면이 대신 보여 준다.
//
// winemac은 창을 처음 띄울 때 `-[NSApplication setActivationPolicy:Regular]`로 프로세스를 Dock에 올린다.
// 그 호출을 가로채 Accessory로 바꾼다: Dock·⌘Tab·메뉴 막대에 없다.
//
// 두 방식이 있다 (환경 변수 TEQUILA_NODOCK_MODE):
// - steam (기본): 창을 완전히 투명하게, 마우스는 통과하게. 화면과 입력은 CEF 디버깅 포트(CDP)로 오간다.
//   명령 줄이 `\steamapps\` 아래면(Steam이 켠 게임) 건드리지 않아 게임은 보통 앱처럼 뜬다.
// - capture: STOVE 같은 다른 클라이언트용. 창을 바탕화면 그림 아래 층에 둔다: 화면에는 안 보이지만 창은 떠 있어
//   Wine이 계속 그리고, Tequila가 ScreenCaptureKit으로 창 화면을 받는다 (투명하게 두면 캡처도 투명하다).
//   입력은 Tequila가 유닉스 소켓(TEQUILA_INPUT_DIR/<pid>.sock)으로 보내면 여기서 맥 이벤트로 만들어 Wine에 넣는다.
//   TEQUILA_NODOCK_ONLY(`;`로 나눈 경로 조각)가 실행 파일 경로에 있는 프로세스만 클라이언트로 다루고, 나머지(클라이언트가 켠 게임)는 그대로 둔다.
//
// Wine이 x86_64(Rosetta)로 돌므로 x86_64로 빌드한다 (scripts/build-app.sh).
#import <AppKit/AppKit.h>
#import <Carbon/Carbon.h>
#import <mach-o/dyld.h>
#import <objc/message.h>
#import <objc/runtime.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/sysctl.h>
#include <sys/un.h>
#include <unistd.h>

static IMP originalPolicy, originalOrder, originalAlpha, originalIgnores, originalShadow, originalLevel;
static IMP originalMiniaturize, originalDeminiaturize, originalIsMiniaturized;

/// 바탕화면 그림(-2147483624) 바로 아래, 화면 맨 밑 배경(-2147483626) 위. 보이지 않지만 캡처된다
static const NSInteger kBelowWallpaper = -2147483625;
/// 최소화한 클라이언트 창의 층. 화면에서 내린 창이라 보이지 않고, Tequila가 창 목록에서 "최소화"로 알아보는 표시다
static const NSInteger kMinimized = -2147483000;
static const char kMinimizedKey;

static BOOL minimizedHere(NSWindow *window) { return objc_getAssociatedObject(window, &kMinimizedKey) != nil; }

static BOOL captureMode(void) {
    static int cached = -1;
    if (cached < 0) {
        const char *mode = getenv("TEQUILA_NODOCK_MODE");
        cached = mode && strcmp(mode, "capture") == 0;
    }
    return cached;
}

/// ps가 보는 것과 같은 지금 명령 줄 (Wine이 윈도우 경로로 바꿔 쓴 뒤면 `C:\...`). 부른 쪽이 free한다.
/// KERN_PROCARGS2는 [argc][맥 실행 파일][널…][인자 argc개][환경 변수…]다. 환경에는 TEQUILA_NODOCK_ONLY 자신이 있으므로
/// 인자까지만 본다 (환경까지 찾으면 모든 프로세스가 클라이언트로 보인다)
static char *copyCommandLine(void) {
    int mib[3] = {CTL_KERN, KERN_PROCARGS2, getpid()};
    size_t size = 0;
    if (sysctl(mib, 3, NULL, &size, NULL, 0) != 0 || size <= sizeof(int)) return NULL;
    char *buffer = calloc(1, size + 1);
    if (!buffer) return NULL;
    if (sysctl(mib, 3, buffer, &size, NULL, 0) != 0 || size <= sizeof(int)) { free(buffer); return NULL; }
    int count = 0;
    memcpy(&count, buffer, sizeof count);
    char *p = buffer + sizeof(int), *end = buffer + size;
    while (p < end && *p) p++;
    while (p < end && !*p) p++;
    char *line = calloc(1, size + 1), *out = line;
    for (int i = 0; line && i < count && p < end; i++) {
        while (p < end && *p) *out++ = *p++;
        if (p < end) { p++; *out++ = ' '; }
    }
    free(buffer);
    return line;
}

/// 건드리지 않을 프로세스(게임)인가. 명령 줄이 윈도우 경로로 바뀐 뒤에 한 번 정한다 (그 전에는 아니라고 본다)
static BOOL isGame(void) {
    static int cached = -1;
    if (cached >= 0) return cached;
    char *line = copyCommandLine();
    if (!line) return NO;
    if (strstr(line, ":\\")) {
        if (!captureMode()) {
            cached = strcasestr(line, "\\steamapps\\") != NULL;
        } else {
            // 실행 파일 자리만 본다: 클라이언트가 게임에 넘기는 인자에 자기 경로가 있어도 게임은 게임이다
            char *exe = strcasestr(line, ".exe");
            if (exe) exe[4] = 0;
            const char *only = getenv("TEQUILA_NODOCK_ONLY");
            BOOL client = NO;
            char *list = strdup(only ? only : ""), *rest = list, *part;
            while (!client && (part = strsep(&rest, ";"))) client = *part && strcasestr(line, part) != NULL;
            free(list);
            cached = !client;
        }
    }
    free(line);
    return cached > 0;
}

static BOOL isClient(void) { return captureMode() && !isGame(); }

static BOOL setPolicy(id self, SEL _cmd, NSApplicationActivationPolicy policy) {
    if (policy == NSApplicationActivationPolicyRegular && !isGame()) policy = NSApplicationActivationPolicyAccessory;
    return ((BOOL (*)(id, SEL, NSApplicationActivationPolicy))originalPolicy)(self, _cmd, policy);
}

// 숨기거나(orderOut) 최소화하면 Win32 쪽에서도 창이 숨어 그리기를 멈추므로 창은 떠 있는 채로 둔다.
// steam: 완전히 투명하게. capture: 바탕화면 아래 층에 (투명하면 캡처도 투명하다). 어느 쪽이든 마우스는 통과한다
static void conceal(NSWindow *window) {
    if (captureMode()) ((void (*)(id, SEL, NSInteger))originalLevel)(window, @selector(setLevel:), minimizedHere(window) ? kMinimized : kBelowWallpaper);
    else ((void (*)(id, SEL, CGFloat))originalAlpha)(window, @selector(setAlphaValue:), 0);
    ((void (*)(id, SEL, BOOL))originalIgnores)(window, @selector(setIgnoresMouseEvents:), YES);
    ((void (*)(id, SEL, BOOL))originalShadow)(window, @selector(setHasShadow:), NO);
}

static void orderWindow(NSWindow *self, SEL _cmd, NSWindowOrderingMode place, NSInteger other) {
    ((void (*)(id, SEL, NSWindowOrderingMode, NSInteger))originalOrder)(self, _cmd, place, other);
    if (!isGame()) conceal(self);
}

static void setAlpha(NSWindow *self, SEL _cmd, CGFloat alpha) {
    ((void (*)(id, SEL, CGFloat))originalAlpha)(self, _cmd, isGame() || captureMode() ? alpha : 0);
}

static void setLevel(NSWindow *self, SEL _cmd, NSInteger level) {
    ((void (*)(id, SEL, NSInteger))originalLevel)(self, _cmd, isClient() ? (minimizedHere(self) ? kMinimized : kBelowWallpaper) : level);
}

// 최소화 (capture): 맥의 최소화는 Dock에 창을 올린다. Wine은 `[super miniaturize:]`로 부르므로 여기서 받아, 화면에서 내리기만 하고
// Wine에는 맥이 최소화한 것처럼 알린다 (알림을 받아 Win32 창을 최소화·복원한다)
static BOOL isMiniaturized(NSWindow *self, SEL _cmd) {
    return isClient() ? minimizedHere(self) : ((BOOL (*)(id, SEL))originalIsMiniaturized)(self, _cmd);
}

static void miniaturize(NSWindow *self, SEL _cmd, id sender) {
    if (!isClient()) { ((void (*)(id, SEL, id))originalMiniaturize)(self, _cmd, sender); return; }
    if (minimizedHere(self)) return;
    NSNotificationCenter *center = NSNotificationCenter.defaultCenter;
    [center postNotificationName:NSWindowWillMiniaturizeNotification object:self];
    objc_setAssociatedObject(self, &kMinimizedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    ((void (*)(id, SEL, NSWindowOrderingMode, NSInteger))originalOrder)(self, @selector(orderWindow:relativeTo:), NSWindowOut, 0);
    ((void (*)(id, SEL, NSInteger))originalLevel)(self, @selector(setLevel:), kMinimized);
    [center postNotificationName:NSWindowDidMiniaturizeNotification object:self];
}

static void deminiaturize(NSWindow *self, SEL _cmd, id sender) {
    if (!isClient()) { ((void (*)(id, SEL, id))originalDeminiaturize)(self, _cmd, sender); return; }
    if (!minimizedHere(self)) return;
    objc_setAssociatedObject(self, &kMinimizedKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    [self orderWindow:NSWindowAbove relativeTo:0];
    [NSNotificationCenter.defaultCenter postNotificationName:NSWindowDidDeminiaturizeNotification object:self];
}

static void setIgnores(NSWindow *self, SEL _cmd, BOOL ignores) {
    ((void (*)(id, SEL, BOOL))originalIgnores)(self, _cmd, isGame() ? ignores : YES);
}

static void setShadow(NSWindow *self, SEL _cmd, BOOL shadow) {
    ((void (*)(id, SEL, BOOL))originalShadow)(self, _cmd, isGame() ? shadow : NO);
}

static IMP swap(Class cls, SEL selector, IMP replacement) {
    Method method = class_getInstanceMethod(cls, selector);
    return method ? method_setImplementation(method, replacement) : NULL;
}

// MARK: - 키보드 (capture)
//
// 클라이언트는 늘 비활성 앱이라 맥 입력기(한글 등)가 Wine 창에 붙지 않는다. winemac은 입력기가 켜져 있으면 키를 입력기로
// 보내므로 그대로는 키가 사라진다. 그래서 이 프로세스에는 키보드가 영문(ABC) 자판이고 입력기가 꺼진 것처럼 보이게 하고,
// 글자는 Tequila가 조합을 끝낸 문자열로 보내 Wine의 입력기 결과(IM_SET_TEXT) 길로 넣는다. 그 길은 입력기가 켜져 있어야
// 받으므로 글자를 넣는 동안만 한국어 입력기가 켜진 것처럼 바꾼다 (키를 다시 보내면 영문으로)

static BOOL textMode;

static TISInputSourceRef copySource(NSString *identifier) {
    NSDictionary *filter = @{(__bridge NSString *)kTISPropertyInputSourceID: identifier};
    CFArrayRef list = TISCreateInputSourceList((__bridge CFDictionaryRef)filter, true);
    TISInputSourceRef source = NULL;
    if (list && CFArrayGetCount(list) > 0) source = (TISInputSourceRef)CFRetain(CFArrayGetValueAtIndex(list, 0));
    if (list) CFRelease(list);
    return source;
}

static TISInputSourceRef tqCurrentSource(void) {
    if (!isClient()) return TISCopyCurrentKeyboardInputSource();
    TISInputSourceRef source = textMode ? copySource(@"com.apple.inputmethod.Korean.2SetKorean") : copySource(@"com.apple.keylayout.ABC");
    if (!source && textMode) source = TISCopyInputSourceForLanguage(CFSTR("ko"));
    return source ? source : TISCopyCurrentKeyboardInputSource();
}

static TISInputSourceRef tqCurrentLayout(void) {
    if (!isClient()) return TISCopyCurrentKeyboardLayoutInputSource();
    TISInputSourceRef source = copySource(@"com.apple.keylayout.ABC");
    return source ? source : TISCopyCurrentKeyboardLayoutInputSource();
}

__attribute__((used, section("__DATA,__interpose"))) static struct { const void *replacement, *original; } interposers[] = {
    {(const void *)tqCurrentSource, (const void *)TISCopyCurrentKeyboardInputSource},
    {(const void *)tqCurrentLayout, (const void *)TISCopyCurrentKeyboardLayoutInputSource},
};

static BOOL inputSourceIsInputMethod(id self, SEL _cmd) { return textMode; }

/// winemac(WineApplicationController)이 올라오면 입력기 확인을 바꿔 둔다
static void patchWine(const struct mach_header *header, intptr_t slide) {
    static BOOL done;
    if (done || !isClient()) return;
    Class controller = objc_getClass("WineApplicationController");
    if (!controller) return;
    swap(controller, NSSelectorFromString(@"inputSourceIsInputMethod"), (IMP)inputSourceIsInputMethod);
    done = YES;
}

static void setTextMode(BOOL on) {
    if (textMode == on) return;
    textMode = on;
    id controller = ((id (*)(id, SEL))objc_msgSend)(objc_getClass("WineApplicationController"), NSSelectorFromString(@"sharedController"));
    SEL changed = NSSelectorFromString(@"keyboardSelectionDidChange:");
    if ([controller respondsToSelector:changed]) ((void (*)(id, SEL, BOOL))objc_msgSend)(controller, changed, YES);
}

// MARK: - 입력 소켓 (capture)
//
// 한 줄에 명령 하나 (공백으로 나눈다, 좌표는 화면 왼쪽 위 기준 포인트):
//   mouse <창 번호> <down|up|drag|move> <x> <y> <단추 0·1·2> <클릭 수> <수정키>
//   scroll <창 번호> <x> <y> <dx> <dy>
//   key <창 번호> <down|up> <키 코드> <수정키>
//   text <창 번호> <글자…>
//   move <창 번호> <x> <y>       창 왼쪽 위를 옮긴다
//   close <창 번호>
//   minimize <창 번호>
//   restore <창 번호>            최소화한 창을 되돌린다

static NSWindow *windowNumbered(NSInteger number) {
    for (NSWindow *window in NSApp.windows)
        if (window.windowNumber == number) return window;
    return nil;
}

static NSPoint screenPoint(CGFloat x, CGFloat y) {
    CGFloat height = NSScreen.screens.firstObject.frame.size.height;
    return NSMakePoint(x, height - y);
}

static void postMouse(NSWindow *window, NSString *kind, CGFloat x, CGFloat y, NSInteger button, NSInteger clicks, NSUInteger flags) {
    NSEventType type;
    if ([kind isEqual:@"down"]) type = button == 1 ? NSEventTypeRightMouseDown : button == 2 ? NSEventTypeOtherMouseDown : NSEventTypeLeftMouseDown;
    else if ([kind isEqual:@"up"]) type = button == 1 ? NSEventTypeRightMouseUp : button == 2 ? NSEventTypeOtherMouseUp : NSEventTypeLeftMouseUp;
    else if ([kind isEqual:@"drag"]) type = button == 1 ? NSEventTypeRightMouseDragged : button == 2 ? NSEventTypeOtherMouseDragged : NSEventTypeLeftMouseDragged;
    else type = NSEventTypeMouseMoved;
    NSPoint location = [window convertPointFromScreen:screenPoint(x, y)];
    BOOL pressing = type == NSEventTypeLeftMouseDown || type == NSEventTypeRightMouseDown || type == NSEventTypeOtherMouseDown;
    NSEvent *event = [NSEvent mouseEventWithType:type location:location modifierFlags:flags
                                       timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:window.windowNumber
                                         context:nil eventNumber:0 clickCount:clicks pressure:pressing ? 1 : 0];
    [NSApp sendEvent:event];
}

static void postScroll(NSWindow *window, CGFloat x, CGFloat y, double dx, double dy) {
    CGEventRef cg = CGEventCreateScrollWheelEvent(NULL, kCGScrollEventUnitPixel, 2, (int32_t)dy, (int32_t)dx);
    if (!cg) return;
    CGEventSetLocation(cg, CGPointMake(x, y));
    // winemac은 이벤트의 창(`[event window]`)이 Wine 창일 때만 휠을 받는다. 만든 이벤트에는 창이 없으므로 창 번호를 적는다
    // (51: NSEvent가 windowNumber로 읽는 자리, 공개 이름은 없다)
    CGEventSetIntegerValueField(cg, (CGEventField)51, window.windowNumber);
    // 시각도 비어 있다: 그대로면 Wine이 며칠 전 입력으로 보고 버린다
    CGEventSetTimestamp(cg, (CGEventTimestamp)(NSProcessInfo.processInfo.systemUptime * NSEC_PER_SEC));
    NSEvent *event = [NSEvent eventWithCGEvent:cg];
    CFRelease(cg);
    if (!event) return;
    [NSApp sendEvent:event];
}

static void postKey(NSWindow *window, BOOL down, unsigned short code, NSUInteger flags) {
    setTextMode(NO);
    NSEvent *event = [NSEvent keyEventWithType:down ? NSEventTypeKeyDown : NSEventTypeKeyUp location:NSZeroPoint modifierFlags:flags
                                     timestamp:NSProcessInfo.processInfo.systemUptime windowNumber:window.windowNumber
                                       context:nil characters:@"" charactersIgnoringModifiers:@"" isARepeat:NO keyCode:code];
    // 키 창이 없으니(비활성 앱) NSApp을 거치지 않고 Wine 창에 바로 넣는다
    SEL post = NSSelectorFromString(@"postKeyEvent:");
    if ([window respondsToSelector:post]) ((void (*)(id, SEL, id))objc_msgSend)(window, post, event);
}

static void postText(NSWindow *window, NSString *text) {
    NSView *view = window.contentView;
    SEL complete = NSSelectorFromString(@"completeText:");
    if (![view respondsToSelector:complete]) return;
    setTextMode(YES);
    ((void (*)(id, SEL, id))objc_msgSend)(view, complete, text);
}

static void handle(NSString *line) {
    NSArray<NSString *> *a = [line componentsSeparatedByString:@" "];
    if (a.count < 2) return;
    NSString *command = a[0];
    NSWindow *window = windowNumbered(a[1].integerValue);
    if (!window) return;
    if ([command isEqual:@"mouse"] && a.count >= 8)
        postMouse(window, a[2], a[3].doubleValue, a[4].doubleValue, a[5].integerValue, a[6].integerValue, (NSUInteger)a[7].longLongValue);
    else if ([command isEqual:@"scroll"] && a.count >= 6)
        postScroll(window, a[2].doubleValue, a[3].doubleValue, a[4].doubleValue, a[5].doubleValue);
    else if ([command isEqual:@"key"] && a.count >= 5)
        postKey(window, [a[2] isEqual:@"down"], (unsigned short)a[3].integerValue, (NSUInteger)a[4].longLongValue);
    else if ([command isEqual:@"text"] && a.count >= 3)
        postText(window, [[a subarrayWithRange:NSMakeRange(2, a.count - 2)] componentsJoinedByString:@" "]);
    else if ([command isEqual:@"move"] && a.count >= 4)
        [window setFrameTopLeftPoint:screenPoint(a[2].doubleValue, a[3].doubleValue)];
    else if ([command isEqual:@"close"])
        [window performClose:nil];
    else if ([command isEqual:@"minimize"])
        [window miniaturize:nil];
    else if ([command isEqual:@"restore"])
        [window deminiaturize:nil];
}

/// TEQUILA_INPUT_DIR/<pid>.sock 에서 명령을 받아 주 스레드에서 처리한다
static void listenForInput(void) {
    const char *dir = getenv("TEQUILA_INPUT_DIR");
    if (!dir || !*dir) return;
    mkdir(dir, 0700);
    struct sockaddr_un address = {0};
    address.sun_family = AF_UNIX;
    if (snprintf(address.sun_path, sizeof address.sun_path, "%s/%d.sock", dir, getpid()) >= (int)sizeof address.sun_path) return;
    int fd = socket(AF_UNIX, SOCK_DGRAM, 0);
    if (fd < 0) return;
    unlink(address.sun_path);
    if (bind(fd, (struct sockaddr *)&address, sizeof address) != 0) { close(fd); return; }
    chmod(address.sun_path, 0600);
    char *path = strdup(address.sun_path);
    atexit_b(^{ unlink(path); });
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INTERACTIVE, 0), ^{
        char buffer[8192];
        for (;;) {
            ssize_t n = recv(fd, buffer, sizeof buffer - 1, 0);
            if (n <= 0) continue;
            buffer[n] = 0;
            NSString *line = [NSString stringWithUTF8String:buffer];
            if (!line) continue;
            dispatch_async(dispatch_get_main_queue(), ^{ handle(line); });
        }
    });
}

__attribute__((constructor)) static void install(void) {
    originalPolicy = swap([NSApplication class], @selector(setActivationPolicy:), (IMP)setPolicy);
    originalAlpha = swap([NSWindow class], @selector(setAlphaValue:), (IMP)setAlpha);
    originalLevel = swap([NSWindow class], @selector(setLevel:), (IMP)setLevel);
    originalIgnores = swap([NSWindow class], @selector(setIgnoresMouseEvents:), (IMP)setIgnores);
    originalShadow = swap([NSWindow class], @selector(setHasShadow:), (IMP)setShadow);
    originalOrder = swap([NSWindow class], @selector(orderWindow:relativeTo:), (IMP)orderWindow);
    if (captureMode()) {
        originalMiniaturize = swap([NSWindow class], @selector(miniaturize:), (IMP)miniaturize);
        originalDeminiaturize = swap([NSWindow class], @selector(deminiaturize:), (IMP)deminiaturize);
        originalIsMiniaturized = swap([NSWindow class], @selector(isMiniaturized), (IMP)isMiniaturized);
        _dyld_register_func_for_add_image(patchWine);
        listenForInput();
    }
}
