// Wine 소리가 맥의 소리 출력을 따라가게 한다 (nodock.m과 같은 라이브러리에 들어간다).
//
// winecoreaudio.drv는 장치 목록과 기본 장치를 프로세스가 켜질 때 한 번만 읽고, 소리 장치(AUHAL)를 만들 때 그 장치에 묶는다.
// 그래서 게임을 켠 뒤 연결한 에어팟으로는 소리가 넘어가지 않고, 쓰던 에어팟이 끊기면 소리가 끊긴 채로 남는다.
//
// 여기서는 Wine이 부르는 CoreAudio 함수 몇 개를 dyld interpose로 가로채, "켜질 때의 기본 출력"으로 만든 장치만 기억했다가
// 맥의 기본 출력이 바뀌면 새 장치로 옮긴다. 게임에서 기본이 아닌 출력을 직접 고른 소리와 마이크(입력)는 건드리지 않는다.
// 다른 프레임워크의 호출은 그대로 지나가게 부른 쪽이 winecoreaudio인지 본다.
//
// TEQUILA_AUDIO_LOG가 있으면 옮긴 일을 stderr에 적는다 (시험용).
#import <AudioToolbox/AudioToolbox.h>
#import <CoreAudio/CoreAudio.h>
#import <Foundation/Foundation.h>
#include <dlfcn.h>
#include <pthread.h>
#include <stdlib.h>
#include <string.h>

typedef struct Unit {
    AudioUnit unit;
    BOOL input;     // 마이크: 따라가지 않는다
    BOOL follows;   // 켜질 때의 기본 출력으로 만든 것
    BOOL started;   // Wine이 재생을 시작했다. 장치가 사라지면 IsRunning이 꺼지므로 따로 기억한다
    struct Unit *next;
} Unit;

static pthread_mutex_t lock = PTHREAD_MUTEX_INITIALIZER;
static Unit *units;
/// Wine이 켜질 때 본 기본 출력의 UID (장치 번호는 다시 연결하면 바뀐다)
static CFStringRef startUID;
static BOOL listening;

#define LOG(...) do { if (getenv("TEQUILA_AUDIO_LOG")) fprintf(stderr, "tequila-audio: " __VA_ARGS__); } while (0)

static AudioObjectPropertyAddress global(AudioObjectPropertySelector selector) {
    return (AudioObjectPropertyAddress){selector, kAudioObjectPropertyScopeGlobal, kAudioObjectPropertyElementMain};
}

static BOOL fromWine(void *caller) {
    Dl_info info;
    return dladdr(caller, &info) && info.dli_fname && strstr(info.dli_fname, "winecoreaudio");
}

static AudioDeviceID defaultOutput(void) {
    AudioObjectPropertyAddress address = global(kAudioHardwarePropertyDefaultOutputDevice);
    AudioDeviceID device = kAudioObjectUnknown;
    UInt32 size = sizeof device;
    if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &address, 0, NULL, &size, &device) != noErr) return kAudioObjectUnknown;
    return device;
}

/// 부른 쪽이 CFRelease한다
static CFStringRef copyUID(AudioDeviceID device) {
    AudioObjectPropertyAddress address = global(kAudioDevicePropertyDeviceUID);
    CFStringRef uid = NULL;
    UInt32 size = sizeof uid;
    if (device == kAudioObjectUnknown) return NULL;
    return AudioObjectGetPropertyData(device, &address, 0, NULL, &size, &uid) == noErr ? uid : NULL;
}

/// lock을 쥐고 부른다
static BOOL isStartDevice(AudioDeviceID device) {
    CFStringRef uid = copyUID(device);
    BOOL same = uid && startUID && CFEqual(uid, startUID);
    if (uid) CFRelease(uid);
    return same;
}

static Unit *find(AudioUnit unit) {
    for (Unit *u = units; u; u = u->next) if (u->unit == unit) return u;
    return NULL;
}

static Unit *findOrAdd(AudioUnit unit) {
    Unit *found = find(unit);
    if (found || !(found = calloc(1, sizeof *found))) return found;
    found->unit = unit;
    found->next = units;
    units = found;
    return found;
}

/// Wine이 쓰던 버퍼 크기를 새 장치에도 맞춘다 (범위를 벗어나면 가까운 값). 실패해도 소리는 난다
static void copyBufferSize(AudioDeviceID from, AudioDeviceID to) {
    AudioObjectPropertyAddress address = global(kAudioDevicePropertyBufferFrameSize);
    UInt32 frames = 0, size = sizeof frames;
    if (AudioObjectGetPropertyData(from, &address, 0, NULL, &size, &frames) != noErr) return;
    AudioObjectPropertyAddress rangeAddress = global(kAudioDevicePropertyBufferFrameSizeRange);
    AudioValueRange range;
    size = sizeof range;
    if (AudioObjectGetPropertyData(to, &rangeAddress, 0, NULL, &size, &range) != noErr) return;
    if (frames < range.mMinimum) frames = range.mMinimum;
    if (frames > range.mMaximum) frames = range.mMaximum;
    AudioObjectSetPropertyData(to, &address, 0, NULL, sizeof frames, &frames);
}

static AudioDeviceID currentDevice(AudioUnit unit) {
    AudioDeviceID device = kAudioObjectUnknown;
    UInt32 size = sizeof device;
    AudioUnitGetProperty(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &device, &size);
    return device;
}

/// 재생 중인 소리 장치를 옮긴다. 형식(Wine이 넣는 쪽)은 남고, 표본율 차이는 AUHAL이 바꿔 준다. lock을 쥐고 부른다
static OSStatus move(Unit *u, AudioDeviceID device) {
    AudioDeviceID old = currentDevice(u->unit);
    if (old == device) return noErr;
    copyBufferSize(old, device);
    AudioOutputUnitStop(u->unit);
    AudioUnitUninitialize(u->unit);
    OSStatus status = AudioUnitSetProperty(u->unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &device, sizeof device);
    OSStatus ready = AudioUnitInitialize(u->unit);
    OSStatus started = u->started ? AudioOutputUnitStart(u->unit) : noErr;
    LOG("move %u -> %u: set %d init %d start %d\n", old, device, (int)status, (int)ready, (int)started);
    return status ? status : ready ? ready : started;
}

static dispatch_queue_t queue(void) {
    static dispatch_queue_t shared;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ shared = dispatch_queue_create("local.tequila.audio", DISPATCH_QUEUE_SERIAL); });
    return shared;
}

/// 블루투스는 기본 출력이 된 직후 잠깐 열리지 않을 수 있어 몇 번 다시 해 본다
static void follow(int attempts) {
    AudioDeviceID device = defaultOutput();
    if (device == kAudioObjectUnknown) return;
    BOOL failed = NO;
    pthread_mutex_lock(&lock);
    for (Unit *u = units; u; u = u->next) if (u->follows && move(u, device) != noErr) failed = YES;
    pthread_mutex_unlock(&lock);
    if (failed && attempts > 1)
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), queue(), ^{ follow(attempts - 1); });
}

static void listen(void) {
    if (listening) return;
    AudioObjectPropertyAddress address = global(kAudioHardwarePropertyDefaultOutputDevice);
    listening = AudioObjectAddPropertyListenerBlock(kAudioObjectSystemObject, &address, queue(),
        ^(UInt32 count, const AudioObjectPropertyAddress *addresses) { follow(3); }) == noErr;
}

// MARK: - 가로챈 함수

static OSStatus getPropertyData(AudioObjectID object, const AudioObjectPropertyAddress *address, UInt32 qualifierSize,
                                const void *qualifier, UInt32 *size, void *data) {
    OSStatus status = AudioObjectGetPropertyData(object, address, qualifierSize, qualifier, size, data);
    if (object != kAudioObjectSystemObject || status != noErr || !address || !data) return status;
    if (address->mSelector == kAudioHardwarePropertyDefaultOutputDevice && fromWine(__builtin_return_address(0))) {
        pthread_mutex_lock(&lock);
        if (startUID) CFRelease(startUID);
        startUID = copyUID(*(AudioDeviceID *)data);
        pthread_mutex_unlock(&lock);
    } else if (address->mSelector == kAudioHardwarePropertyTranslateUIDToDevice && qualifier
               && *(AudioDeviceID *)data == kAudioObjectUnknown && fromWine(__builtin_return_address(0))) {
        // 켜질 때의 기본 출력(에어팟)이 끊긴 뒤 새로 여는 소리는 지금 기본 출력으로
        pthread_mutex_lock(&lock);
        BOOL start = startUID && CFEqual(*(CFStringRef *)qualifier, startUID);
        pthread_mutex_unlock(&lock);
        if (start) *(AudioDeviceID *)data = defaultOutput();
    }
    return status;
}

static OSStatus setProperty(AudioUnit unit, AudioUnitPropertyID property, AudioUnitScope scope, AudioUnitElement element,
                            const void *data, UInt32 size) {
    BOOL enable = property == kAudioOutputUnitProperty_EnableIO && scope == kAudioUnitScope_Input;
    BOOL device = property == kAudioOutputUnitProperty_CurrentDevice;
    if ((!enable && !device) || !data || size < sizeof(UInt32) || !fromWine(__builtin_return_address(0)))
        return AudioUnitSetProperty(unit, property, scope, element, data, size);

    if (enable) {
        OSStatus status = AudioUnitSetProperty(unit, property, scope, element, data, size);
        if (status == noErr && *(const UInt32 *)data) {
            pthread_mutex_lock(&lock);
            Unit *u = findOrAdd(unit);
            if (u) u->input = YES;
            pthread_mutex_unlock(&lock);
        }
        return status;
    }

    pthread_mutex_lock(&lock);
    AudioDeviceID wanted = *(const AudioDeviceID *)data, now = defaultOutput();
    Unit *u = findOrAdd(unit);
    // 끊긴 장치 대신 넘겨준 지금 기본 출력(now)도 같은 것으로 본다
    if (u && !u->input && now != kAudioObjectUnknown && (isStartDevice(wanted) || wanted == now)) {
        listen();
        u->follows = YES;
        if (wanted != now) { copyBufferSize(wanted, now); LOG("open %u instead of %u\n", now, wanted); }
        wanted = now;
    }
    OSStatus status = AudioUnitSetProperty(unit, property, scope, element, &wanted, sizeof wanted);
    pthread_mutex_unlock(&lock);
    return status;
}

static void setStarted(AudioUnit unit, BOOL started) {
    Unit *u = find(unit);
    if (u) u->started = started;
}

static OSStatus start(AudioUnit unit) {
    if (!fromWine(__builtin_return_address(0))) return AudioOutputUnitStart(unit);
    pthread_mutex_lock(&lock);
    setStarted(unit, YES);
    OSStatus status = AudioOutputUnitStart(unit);
    if (status != noErr) setStarted(unit, NO);
    pthread_mutex_unlock(&lock);
    return status;
}

static OSStatus stop(AudioUnit unit) {
    if (!fromWine(__builtin_return_address(0))) return AudioOutputUnitStop(unit);
    pthread_mutex_lock(&lock);
    setStarted(unit, NO);
    OSStatus status = AudioOutputUnitStop(unit);
    pthread_mutex_unlock(&lock);
    return status;
}

static OSStatus dispose(AudioComponentInstance unit) {
    if (!fromWine(__builtin_return_address(0))) return AudioComponentInstanceDispose(unit);
    pthread_mutex_lock(&lock);
    for (Unit **p = &units; *p; p = &(*p)->next)
        if ((*p)->unit == unit) { Unit *gone = *p; *p = gone->next; free(gone); break; }
    OSStatus status = AudioComponentInstanceDispose(unit);
    pthread_mutex_unlock(&lock);
    return status;
}

#define INTERPOSE(replacement, original) \
    __attribute__((used, section("__DATA,__interpose"))) static const struct { const void *new, *old; } \
    interpose_##original = {(const void *)(replacement), (const void *)(original)}

INTERPOSE(getPropertyData, AudioObjectGetPropertyData);
INTERPOSE(setProperty, AudioUnitSetProperty);
INTERPOSE(start, AudioOutputUnitStart);
INTERPOSE(stop, AudioOutputUnitStop);
INTERPOSE(dispose, AudioComponentInstanceDispose);
