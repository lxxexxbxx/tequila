// Wine 프로세스에 끼워 넣는(DYLD_INSERT_LIBRARIES) 작은 라이브러리: Dock 아이콘 없이(액세서리 앱으로) 뜨게 한다.
//
// winemac은 창을 처음 띄울 때 `-[NSApplication setActivationPolicy:Regular]`로 프로세스를 Dock에 올린다.
// 그 호출을 가로채 Accessory로 바꾼다: Dock·⌘Tab·메뉴 막대에 없다. 창은 떠 있되 투명하고 마우스가 통과한다(아래 conceal).
// Tequila는 Windows 화면에 보이는 Steam(steam.exe, steamwebhelper)에만 넣는다. Steam이 켜는 게임도 환경을 물려받으므로
// 명령 줄이 `\steamapps\` 아래면(게임) 건드리지 않아 게임은 보통 앱처럼 Dock에 뜬다.
// Wine이 x86_64(Rosetta)로 돌므로 x86_64로 빌드한다 (scripts/build-app.sh).
#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#include <stdlib.h>
#include <strings.h>
#include <sys/sysctl.h>
#include <unistd.h>

static IMP originalPolicy, originalOrder, originalAlpha, originalIgnores, originalShadow;

/// ps가 보는 것과 같은 지금 명령 줄(Wine이 윈도우 경로로 바꿔 쓴 뒤)에 `\steamapps\`가 있으면 게임.
/// 창을 띄울 때는 이미 바뀌어 있으므로 처음 물을 때 한 번 정한다
static BOOL isGame(void) {
    static int cached = -1;
    if (cached >= 0) return cached;
    int mib[3] = {CTL_KERN, KERN_PROCARGS2, getpid()};
    size_t size = 0;
    if (sysctl(mib, 3, NULL, &size, NULL, 0) != 0 || size == 0) return NO;
    char *buffer = malloc(size);
    if (!buffer) return NO;
    BOOL game = NO;
    if (sysctl(mib, 3, buffer, &size, NULL, 0) == 0) {
        for (size_t i = sizeof(int); i + 11 <= size; i++) {
            if (strncasecmp(buffer + i, "\\steamapps\\", 11) == 0) { game = YES; break; }
        }
        cached = game;
    }
    free(buffer);
    return game;
}

static BOOL setPolicy(id self, SEL _cmd, NSApplicationActivationPolicy policy) {
    if (policy == NSApplicationActivationPolicyRegular && !isGame()) policy = NSApplicationActivationPolicyAccessory;
    return ((BOOL (*)(id, SEL, NSApplicationActivationPolicy))originalPolicy)(self, _cmd, policy);
}

// Steam의 맥 창은 CEF 화면이 검게 나올 뿐이라 보일 필요가 없다 (Tequila의 Windows 화면이 대신 보인다).
// 완전히 투명하게, 마우스는 통과하게 둔다. 숨기거나(orderOut) 최소화하면 Win32 쪽에서도 창이 숨어 CEF가 그리기를 멈추므로
// 창은 떠 있는 채로 둔다. 다른 앱의 창은 맥이 숨기기(hide)를 늘 들어주지 않아(액세서리 앱) 여기서 한다
static void conceal(NSWindow *window) {
    ((void (*)(id, SEL, CGFloat))originalAlpha)(window, @selector(setAlphaValue:), 0);
    ((void (*)(id, SEL, BOOL))originalIgnores)(window, @selector(setIgnoresMouseEvents:), YES);
    ((void (*)(id, SEL, BOOL))originalShadow)(window, @selector(setHasShadow:), NO);
}

static void orderWindow(NSWindow *self, SEL _cmd, NSWindowOrderingMode place, NSInteger other) {
    ((void (*)(id, SEL, NSWindowOrderingMode, NSInteger))originalOrder)(self, _cmd, place, other);
    if (!isGame()) conceal(self);
}

static void setAlpha(NSWindow *self, SEL _cmd, CGFloat alpha) {
    ((void (*)(id, SEL, CGFloat))originalAlpha)(self, _cmd, isGame() ? alpha : 0);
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

__attribute__((constructor)) static void install(void) {
    originalPolicy = swap([NSApplication class], @selector(setActivationPolicy:), (IMP)setPolicy);
    originalAlpha = swap([NSWindow class], @selector(setAlphaValue:), (IMP)setAlpha);
    originalIgnores = swap([NSWindow class], @selector(setIgnoresMouseEvents:), (IMP)setIgnores);
    originalShadow = swap([NSWindow class], @selector(setHasShadow:), (IMP)setShadow);
    originalOrder = swap([NSWindow class], @selector(orderWindow:relativeTo:), (IMP)orderWindow);
}
