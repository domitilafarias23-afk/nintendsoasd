#import "MupenBridge.h"
#import <AVFoundation/AVFoundation.h>
#include "libretro.h"

#include <atomic>
#include <chrono>
#include <cstring>
#include <limits.h>
#include <stdarg.h>

static __unsafe_unretained MupenBridge *gActiveBridge;
static char gSystemDirectory[PATH_MAX];
static char gSaveDirectory[PATH_MAX];
static std::atomic<int> gPerformancePreset{0};

@interface MupenBridge ()
- (void)publishVideo:(const void *)data width:(unsigned)width height:(unsigned)height pitch:(size_t)pitch;
- (void)consumeAudio:(const int16_t *)samples frames:(size_t)frames;
- (int16_t)inputForDevice:(unsigned)device index:(unsigned)index identifier:(unsigned)identifier;
@end

static NSError *n64_bridge_error(NSInteger code, NSString *message) {
    return [NSError errorWithDomain:@"N64Emulator" code:code
                           userInfo:@{NSLocalizedDescriptionKey: message}];
}

static void n64_log(enum retro_log_level level, const char *format, ...)
{
    if (!format) return;
    va_list args;
    va_start(args, format);
    NSString *message = [[NSString alloc] initWithFormat:[NSString stringWithUTF8String:format] arguments:args];
    va_end(args);
    NSLog(@"[Mupen64Plus] %@", message);
}

static bool n64_environment(unsigned command, void *data)
{
    switch (command)
    {
        case RETRO_ENVIRONMENT_GET_SYSTEM_DIRECTORY:
            if (data) { *static_cast<const char **>(data) = gSystemDirectory; return true; }
            return false;
        case RETRO_ENVIRONMENT_GET_SAVE_DIRECTORY:
            if (data) { *static_cast<const char **>(data) = gSaveDirectory; return true; }
            return false;
        case RETRO_ENVIRONMENT_SET_PIXEL_FORMAT:
            return data && *static_cast<unsigned *>(data) == RETRO_PIXEL_FORMAT_XRGB8888;
        case RETRO_ENVIRONMENT_GET_CORE_OPTIONS_VERSION:
            if (data) { *static_cast<unsigned *>(data) = 2; return true; }
            return false;
        case RETRO_ENVIRONMENT_SET_CORE_OPTIONS:
        case RETRO_ENVIRONMENT_SET_CORE_OPTIONS_INTL:
        case RETRO_ENVIRONMENT_SET_CORE_OPTIONS_V2:
        case RETRO_ENVIRONMENT_SET_CORE_OPTIONS_V2_INTL:
        case RETRO_ENVIRONMENT_SET_VARIABLES:
        case RETRO_ENVIRONMENT_SET_INPUT_DESCRIPTORS:
        case RETRO_ENVIRONMENT_SET_CONTROLLER_INFO:
            return true;
        case RETRO_ENVIRONMENT_GET_LANGUAGE:
            if (data) { *static_cast<unsigned *>(data) = RETRO_LANGUAGE_PORTUGUESE_BRAZIL; return true; }
            return false;
        case RETRO_ENVIRONMENT_GET_VARIABLE:
        {
            auto *variable = static_cast<retro_variable *>(data);
            if (!variable || !variable->key) return false;

            // Input defaults must be explicitly returned. In particular,
            // Mupen multiplies every Control Stick value by astick_sensitivity.
            // Leaving this option unanswered leaves the global at zero and
            // silently turns the analog stick into a permanently neutral axis.
            if (strstr(variable->key, "-astick-deadzone")) variable->value = "5";
            else if (strstr(variable->key, "-astick-sensitivity")) variable->value = "100";
            // Independent A/B/C/Z/R/L mapping matches the on-screen N64 pad.
            else if (strstr(variable->key, "-alt-map")) variable->value = "True";
            else if (strstr(variable->key, "-r-cbutton")) variable->value = "C1";
            else if (strstr(variable->key, "-l-cbutton")) variable->value = "C2";
            else if (strstr(variable->key, "-d-cbutton")) variable->value = "C3";
            else if (strstr(variable->key, "-u-cbutton")) variable->value = "C4";

            // This iOS build uses the software RDP path. The iOS Makefile
            // disables Dynarec; cached_interpreter is the supported CPU mode.
            else if (strstr(variable->key, "-rdp-plugin")) variable->value = "angrylion";
            else if (strstr(variable->key, "-rsp-plugin")) variable->value = "hle";
            else if (strstr(variable->key, "-cpucore")) variable->value = "cached_interpreter";

            // Keep the software renderer on its fastest supported settings.
            else if (strstr(variable->key, "-angrylion-multithread")) variable->value = "all threads";
            else if (strstr(variable->key, "-angrylion-sync")) variable->value = "Low";
            else if (strstr(variable->key, "-angrylion-vioverlay"))
                variable->value = gPerformancePreset.load() == 0 ? "Unfiltered" : "Filtered";
            else if (strstr(variable->key, "-angrylion-overscan")) variable->value = "disabled";

            // Default controller pak and expansion choices.
            else if (strstr(variable->key, "-pak1")) variable->value = "memory";
            else if (strstr(variable->key, "-pak2") || strstr(variable->key, "-pak3") || strstr(variable->key, "-pak4")) variable->value = "none";
            else return false;
            return true;
        }
        case RETRO_ENVIRONMENT_GET_VARIABLE_UPDATE:
            if (data) { *static_cast<bool *>(data) = false; return true; }
            return false;
        case RETRO_ENVIRONMENT_GET_LOG_INTERFACE:
            if (data) { static_cast<retro_log_callback *>(data)->log = n64_log; return true; }
            return false;
        case RETRO_ENVIRONMENT_GET_INPUT_BITMASKS:
            if (data) { *static_cast<bool *>(data) = true; return true; }
            return false;
        case RETRO_ENVIRONMENT_SET_SUPPORT_NO_GAME:
            return true;
        default:
            return false;
    }
}

static void n64_video_refresh(const void *data, unsigned width, unsigned height, size_t pitch)
{
    @autoreleasepool {
        MupenBridge *bridge = gActiveBridge;
        if (bridge && data && data != RETRO_HW_FRAME_BUFFER_VALID && width && height)
            [bridge publishVideo:data width:width height:height pitch:pitch];
    }
}

static void n64_audio_sample(int16_t left, int16_t right)
{
    @autoreleasepool {
        int16_t samples[2] = { left, right };
        MupenBridge *bridge = gActiveBridge;
        if (bridge) [bridge consumeAudio:samples frames:1];
    }
}

static size_t n64_audio_sample_batch(const int16_t *data, size_t frames)
{
    @autoreleasepool {
        MupenBridge *bridge = gActiveBridge;
        if (bridge && data && frames) [bridge consumeAudio:data frames:frames];
    }
    return frames;
}

static void n64_input_poll(void) {}

static int16_t n64_input_state(unsigned port, unsigned device, unsigned index, unsigned id)
{
    if (port != 0) return 0;
    MupenBridge *bridge = gActiveBridge;
    return bridge ? [bridge inputForDevice:device index:index identifier:id] : 0;
}

@implementation MupenBridge {
    std::atomic_bool _running;
    std::atomic_bool _paused;
    std::atomic_bool _videoPublishPending;
    std::atomic<unsigned short> _buttons;
    std::atomic<int16_t> _analogX;
    std::atomic<int16_t> _analogY;
    std::atomic<uint64_t> _lastFrameDurationNanoseconds;
    BOOL _initialized;
    AVAudioEngine *_audioEngine;
    AVAudioPlayerNode *_audioPlayer;
    AVAudioFormat *_audioFormat;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _running.store(false);
        _paused.store(false);
        _videoPublishPending.store(false);
        _buttons.store(0);
        _analogX.store(0);
        _analogY.store(0);
        _lastFrameDurationNanoseconds.store(0);
        // Keep references so the static linker includes the actual Libretro core.
        auto volatile apiVersion = &retro_api_version;
        auto volatile initCore = &retro_init;
        auto volatile deinitCore = &retro_deinit;
        auto volatile runCore = &retro_run;
        auto volatile loadGame = &retro_load_game;
        auto volatile unloadGame = &retro_unload_game;
        auto volatile serializeSize = &retro_serialize_size;
        auto volatile serialize = &retro_serialize;
        auto volatile unserialize = &retro_unserialize;
        auto volatile setEnvironment = &retro_set_environment;
        auto volatile setVideo = &retro_set_video_refresh;
        auto volatile setAudio = &retro_set_audio_sample;
        auto volatile setAudioBatch = &retro_set_audio_sample_batch;
        auto volatile setInputPoll = &retro_set_input_poll;
        auto volatile setInputState = &retro_set_input_state;
        auto volatile setControllerDevice = &retro_set_controller_port_device;
        NSLog(@"[N64] Libretro API=%u linked=%d saveStates=%d",
              apiVersion(),
              initCore && deinitCore && runCore && loadGame && unloadGame &&
              setEnvironment && setVideo && setAudio && setAudioBatch &&
              setInputPoll && setInputState && setControllerDevice,
              serializeSize && serialize && unserialize);
    }
    return self;
}

- (BOOL)isRunning { return _running.load(); }
- (BOOL)isPaused { return _paused.load(); }

- (void)setPerformancePreset:(NSInteger)preset {
    gPerformancePreset.store(preset == 1 ? 1 : 0);
}

- (double)lastFrameTimeMilliseconds {
    return (double)_lastFrameDurationNanoseconds.load() / 1000000.0;
}

- (BOOL)prepareDirectories:(NSError **)error {
    NSFileManager *fm = NSFileManager.defaultManager;
    NSURL *documents = [fm URLsForDirectory:NSDocumentDirectory inDomains:NSUserDomainMask].firstObject;
    NSURL *system = [documents URLByAppendingPathComponent:@"System" isDirectory:YES];
    NSURL *save = [documents URLByAppendingPathComponent:@"Saves" isDirectory:YES];
    if (![fm createDirectoryAtURL:system withIntermediateDirectories:YES attributes:nil error:error] ||
        ![fm createDirectoryAtURL:save withIntermediateDirectories:YES attributes:nil error:error]) return NO;
    strlcpy(gSystemDirectory, system.fileSystemRepresentation, sizeof(gSystemDirectory));
    strlcpy(gSaveDirectory, save.fileSystemRepresentation, sizeof(gSaveDirectory));
    return YES;
}

- (BOOL)startAudio:(NSError **)error {
    [AVAudioSession.sharedInstance setCategory:AVAudioSessionCategoryPlayback
                                          mode:AVAudioSessionModeDefault
                                       options:AVAudioSessionCategoryOptionMixWithOthers
                                         error:nil];
    [AVAudioSession.sharedInstance setActive:YES error:nil];
    _audioEngine = [[AVAudioEngine alloc] init];
    _audioPlayer = [[AVAudioPlayerNode alloc] init];
    _audioFormat = [[AVAudioFormat alloc] initWithCommonFormat:AVAudioPCMFormatFloat32
                                                    sampleRate:44100
                                                      channels:2
                                                   interleaved:NO];
    [_audioEngine attachNode:_audioPlayer];
    [_audioEngine connect:_audioPlayer to:_audioEngine.mainMixerNode format:_audioFormat];
    if (![_audioEngine startAndReturnError:error]) return NO;
    [_audioPlayer play];
    return YES;
}

- (BOOL)loadROMAtPath:(NSString *)path error:(NSError **)error {
    if (_running.load()) [self stop];
    if (![self prepareDirectories:error]) return NO;

    NSData *rom = [NSData dataWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:error];
    if (!rom || rom.length == 0) return NO;
    if (![self startAudio:error]) return NO;

    gActiveBridge = self;
    retro_set_environment(n64_environment);
    retro_set_video_refresh(n64_video_refresh);
    retro_set_audio_sample(n64_audio_sample);
    retro_set_audio_sample_batch(n64_audio_sample_batch);
    retro_set_input_poll(n64_input_poll);
    retro_set_input_state(n64_input_state);
    retro_init();
    _initialized = YES;

    // Mupen64Plus-Next accepts a standard RetroPad on port zero. The core
    // separately polls RETRO_DEVICE_ANALOG for its Control Stick axes.
    retro_set_controller_port_device(0, RETRO_DEVICE_JOYPAD);

    retro_game_info game = {};
    game.path = path.fileSystemRepresentation;
    game.data = rom.bytes;
    game.size = rom.length;
    if (!retro_load_game(&game)) {
        retro_deinit();
        _initialized = NO;
        gActiveBridge = nil;
        [_audioPlayer stop];
        [_audioEngine stop];
        if (error) *error = n64_bridge_error(1003, @"O núcleo não conseguiu abrir esta ROM. Confira se o arquivo é uma ROM N64 válida e tente novamente.");
        return NO;
    }

    _buttons.store(0);
    _analogX.store(0);
    _analogY.store(0);
    _paused.store(false);
    _running.store(true);
    NSLog(@"[N64] ROM carregada: %@ (%lu bytes)", path.lastPathComponent, (unsigned long)rom.length);
    return YES;
}

- (void)runFrame {
    if (!_running.load() || _paused.load()) return;

    const auto start = std::chrono::steady_clock::now();
    retro_run();
    const auto elapsed = std::chrono::steady_clock::now() - start;
    _lastFrameDurationNanoseconds.store(
        (uint64_t)std::chrono::duration_cast<std::chrono::nanoseconds>(elapsed).count()
    );
}

- (void)setButton:(N64Button)button pressed:(BOOL)pressed {
    if (button < N64ButtonUp || button > N64ButtonR) return;
    const unsigned short mask = (unsigned short)(1u << button);
    if (pressed) _buttons.fetch_or(mask);
    else _buttons.fetch_and((unsigned short)~mask);
}

- (void)setAnalogX:(int16_t)x y:(int16_t)y {
    _analogX.store(x);
    _analogY.store(y);
}

- (int16_t)inputForDevice:(unsigned)device index:(unsigned)index identifier:(unsigned)identifier {
    const unsigned short state = _buttons.load();
    auto down = [state](N64Button button) { return (state & (1u << button)) != 0; };

    // Mupen polls the left analog stick separately from the digital RetroPad.
    if (device == RETRO_DEVICE_ANALOG) {
        if (identifier > RETRO_DEVICE_ID_ANALOG_Y) return 0;

        if (index == RETRO_DEVICE_INDEX_ANALOG_LEFT) {
            return identifier == RETRO_DEVICE_ID_ANALOG_X ? _analogX.load() : _analogY.load();
        }

        // C-button panel also provides right-stick axis values.
        if (index == RETRO_DEVICE_INDEX_ANALOG_RIGHT) {
            if (identifier == RETRO_DEVICE_ID_ANALOG_X) {
                if (down(N64ButtonCLeft)) return -32767;
                if (down(N64ButtonCRight)) return 32767;
            } else {
                if (down(N64ButtonCUp)) return -32767;
                if (down(N64ButtonCDown)) return 32767;
            }
        }
        return 0;
    }

    if (device != RETRO_DEVICE_JOYPAD || index != 0) return 0;

    // The stick is also exposed as digital D-pad input for games that poll it.
    const int16_t axisX = _analogX.load();
    const int16_t axisY = _analogY.load();
    const int16_t deadzone = 8500;

    bool pressed = false;
    switch (identifier) {
        case RETRO_DEVICE_ID_JOYPAD_UP:
            pressed = down(N64ButtonUp) || axisY < -deadzone; break;
        case RETRO_DEVICE_ID_JOYPAD_DOWN:
            pressed = down(N64ButtonDown) || axisY > deadzone; break;
        case RETRO_DEVICE_ID_JOYPAD_LEFT:
            pressed = down(N64ButtonLeft) || axisX < -deadzone; break;
        case RETRO_DEVICE_ID_JOYPAD_RIGHT:
            pressed = down(N64ButtonRight) || axisX > deadzone; break;
        case RETRO_DEVICE_ID_JOYPAD_B: pressed = down(N64ButtonA); break;
        case RETRO_DEVICE_ID_JOYPAD_Y: pressed = down(N64ButtonB); break;
        // Mupen's alternate mapping: X/A/L/R are C-Up/Down/Left/Right.
        case RETRO_DEVICE_ID_JOYPAD_X: pressed = down(N64ButtonCUp); break;
        case RETRO_DEVICE_ID_JOYPAD_A: pressed = down(N64ButtonCDown); break;
        case RETRO_DEVICE_ID_JOYPAD_L: pressed = down(N64ButtonCLeft); break;
        case RETRO_DEVICE_ID_JOYPAD_R: pressed = down(N64ButtonCRight); break;
        case RETRO_DEVICE_ID_JOYPAD_START: pressed = down(N64ButtonStart); break;
        case RETRO_DEVICE_ID_JOYPAD_SELECT: pressed = down(N64ButtonL); break;
        case RETRO_DEVICE_ID_JOYPAD_L2: pressed = down(N64ButtonZ); break;
        case RETRO_DEVICE_ID_JOYPAD_R2: pressed = down(N64ButtonR); break;
        case RETRO_DEVICE_ID_JOYPAD_MASK:
            return (down(N64ButtonUp) || axisY < -deadzone ? (1 << RETRO_DEVICE_ID_JOYPAD_UP) : 0) |
                   (down(N64ButtonDown) || axisY > deadzone ? (1 << RETRO_DEVICE_ID_JOYPAD_DOWN) : 0) |
                   (down(N64ButtonLeft) || axisX < -deadzone ? (1 << RETRO_DEVICE_ID_JOYPAD_LEFT) : 0) |
                   (down(N64ButtonRight) || axisX > deadzone ? (1 << RETRO_DEVICE_ID_JOYPAD_RIGHT) : 0) |
                   (down(N64ButtonA) ? (1 << RETRO_DEVICE_ID_JOYPAD_B) : 0) |
                   (down(N64ButtonB) ? (1 << RETRO_DEVICE_ID_JOYPAD_Y) : 0) |
                   (down(N64ButtonCUp) ? (1 << RETRO_DEVICE_ID_JOYPAD_X) : 0) |
                   (down(N64ButtonCDown) ? (1 << RETRO_DEVICE_ID_JOYPAD_A) : 0) |
                   (down(N64ButtonCLeft) ? (1 << RETRO_DEVICE_ID_JOYPAD_L) : 0) |
                   (down(N64ButtonCRight) ? (1 << RETRO_DEVICE_ID_JOYPAD_R) : 0) |
                   (down(N64ButtonStart) ? (1 << RETRO_DEVICE_ID_JOYPAD_START) : 0) |
                   (down(N64ButtonL) ? (1 << RETRO_DEVICE_ID_JOYPAD_SELECT) : 0) |
                   (down(N64ButtonZ) ? (1 << RETRO_DEVICE_ID_JOYPAD_L2) : 0) |
                   (down(N64ButtonR) ? (1 << RETRO_DEVICE_ID_JOYPAD_R2) : 0);
        default: break;
    }
    return pressed ? 1 : 0;
}

- (BOOL)saveStateToPath:(NSString *)path error:(NSError **)error {
    if (!_running.load()) {
        if (error) *error = n64_bridge_error(1100, @"Abra um jogo antes de salvar o estado.");
        return NO;
    }

    const size_t stateSize = retro_serialize_size();
    const size_t maxStateSize = 128u * 1024u * 1024u;
    if (stateSize == 0 || stateSize > maxStateSize) {
        if (error) *error = n64_bridge_error(1101, @"Este núcleo não disponibilizou um tamanho válido para o save state.");
        return NO;
    }

    NSMutableData *state = [NSMutableData dataWithLength:(NSUInteger)stateSize];
    if (!state || !retro_serialize(state.mutableBytes, stateSize)) {
        if (error) *error = n64_bridge_error(1102, @"O núcleo não conseguiu criar o save state neste momento.");
        return NO;
    }

    return [state writeToFile:path options:NSDataWritingAtomic error:error];
}

- (BOOL)loadStateFromPath:(NSString *)path error:(NSError **)error {
    if (!_running.load()) {
        if (error) *error = n64_bridge_error(1110, @"Abra o jogo correspondente antes de carregar o estado.");
        return NO;
    }

    NSData *state = [NSData dataWithContentsOfFile:path options:NSDataReadingMappedIfSafe error:error];
    if (!state) return NO;

    const size_t expectedSize = retro_serialize_size();
    const size_t maxStateSize = 128u * 1024u * 1024u;
    if (expectedSize == 0 || state.length == 0 || state.length > maxStateSize || state.length != expectedSize) {
        if (error) *error = n64_bridge_error(1111, @"Este arquivo não corresponde ao tamanho de estado esperado para o jogo/núcleo atual.");
        return NO;
    }

    if (!retro_unserialize(state.bytes, state.length)) {
        if (error) *error = n64_bridge_error(1112, @"O núcleo recusou este save state. Ele pode estar corrompido ou ser de outra versão.");
        return NO;
    }
    return YES;
}

- (void)publishVideo:(const void *)data width:(unsigned)width height:(unsigned)height pitch:(size_t)pitch {
    // Keep at most one UI frame pending. This avoids queuing stale UIImage
    // copies when the renderer produces frames faster than SwiftUI can present.
    if (_videoPublishPending.exchange(true)) return;

    if (!self.videoFrameHandler || pitch < width * 4 || height > 2048 || width > 2048) {
        _videoPublishPending.store(false);
        return;
    }

    NSData *pixels = [NSData dataWithBytes:data length:pitch * height];
    CGDataProviderRef provider = CGDataProviderCreateWithCFData((__bridge CFDataRef)pixels);
    CGColorSpaceRef colorSpace = CGColorSpaceCreateDeviceRGB();
    CGImageRef cgImage = CGImageCreate(width, height, 8, 32, pitch, colorSpace,
        kCGBitmapByteOrder32Little | kCGImageAlphaNoneSkipFirst, provider, NULL, NO, kCGRenderingIntentDefault);

    if (cgImage) {
        UIImage *frame = [UIImage imageWithCGImage:cgImage scale:1 orientation:UIImageOrientationUp];
        void (^handler)(UIImage *) = self.videoFrameHandler;
        dispatch_async(dispatch_get_main_queue(), ^{
            if (handler) handler(frame);
            self->_videoPublishPending.store(false);
        });
        CGImageRelease(cgImage);
    } else {
        _videoPublishPending.store(false);
    }

    CGColorSpaceRelease(colorSpace);
    CGDataProviderRelease(provider);
}

- (void)consumeAudio:(const int16_t *)samples frames:(size_t)frames {
    if (!_audioPlayer || !_audioEngine.isRunning || !samples || frames == 0 || frames > 8192) return;
    AVAudioPCMBuffer *buffer = [[AVAudioPCMBuffer alloc] initWithPCMFormat:_audioFormat frameCapacity:(AVAudioFrameCount)frames];
    if (!buffer) return;
    buffer.frameLength = (AVAudioFrameCount)frames;
    float *left = buffer.floatChannelData[0];
    float *right = buffer.floatChannelData[1];
    for (size_t i = 0; i < frames; ++i) {
        left[i] = samples[i * 2] / 32768.0f;
        right[i] = samples[i * 2 + 1] / 32768.0f;
    }
    [_audioPlayer scheduleBuffer:buffer completionHandler:nil];
}

- (void)setPaused:(BOOL)paused {
    _paused.store(paused);
    if (paused) [_audioPlayer pause];
    else if (_running.load()) [_audioPlayer play];
}

- (void)stop {
    if (_running.exchange(false)) {
        retro_unload_game();
        if (_initialized) retro_deinit();
    } else if (_initialized) {
        retro_deinit();
    }
    _initialized = NO;
    _paused.store(false);
    _buttons.store(0);
    _analogX.store(0);
    _analogY.store(0);
    _lastFrameDurationNanoseconds.store(0);
    _videoPublishPending.store(false);
    [_audioPlayer stop];
    [_audioEngine stop];
    _audioPlayer = nil;
    _audioEngine = nil;
    _audioFormat = nil;
    gActiveBridge = nil;
}

- (void)dealloc { [self stop]; }
@end
