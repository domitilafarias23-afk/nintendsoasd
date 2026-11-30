#import "MupenBridge.h"
#include "libretro.h"

@implementation MupenBridge {
    BOOL _running;
    BOOL _paused;
    BOOL _coreLinked;
    unsigned int _coreAPIVersion;
}

- (instancetype)init {
    self = [super init];
    if (self) {
        // Keep references to the real Libretro entry points. This makes the
        // static linker pull the core objects into the app executable instead
        // of producing an IPA that merely has a -l search flag.
        auto volatile apiVersion = &retro_api_version;
        auto volatile initCore = &retro_init;
        auto volatile deinitCore = &retro_deinit;
        auto volatile runCore = &retro_run;
        auto volatile loadGame = &retro_load_game;
        auto volatile unloadGame = &retro_unload_game;
        auto volatile setEnvironment = &retro_set_environment;
        auto volatile setVideo = &retro_set_video_refresh;
        auto volatile setAudio = &retro_set_audio_sample;
        auto volatile setAudioBatch = &retro_set_audio_sample_batch;
        auto volatile setInputPoll = &retro_set_input_poll;
        auto volatile setInputState = &retro_set_input_state;

        _coreLinked = apiVersion && initCore && deinitCore && runCore &&
            loadGame && unloadGame && setEnvironment && setVideo &&
            setAudio && setAudioBatch && setInputPoll && setInputState;
        _coreAPIVersion = _coreLinked ? apiVersion() : 0;
        NSLog(@"[N64] Libretro core linked=%d API=%u", _coreLinked, _coreAPIVersion);
    }
    return self;
}

- (BOOL)isRunning { return _running; }

- (BOOL)loadROMAtPath:(NSString *)path error:(NSError **)error {
    NSString *message = _coreLinked
        ? @"O núcleo Libretro foi incorporado, mas a ponte de vídeo, áudio, controles e execução ainda precisa ser concluída. Esta versão ainda não inicia jogos."
        : @"O núcleo Libretro não foi incorporado ao executável.";
    if (error) {
        *error = [NSError errorWithDomain:@"N64Emulator"
                                     code:(_coreLinked ? 1002 : 1001)
                                 userInfo:@{ NSLocalizedDescriptionKey: message }];
    }
    return NO;
}

- (void)setButton:(N64Button)button pressed:(BOOL)pressed {
    // The frontend must forward this to the Libretro joypad input callback.
}

- (void)setPaused:(BOOL)paused {
    _paused = paused;
    // The frontend must gate retro_run while paused.
}

- (void)stop {
    _running = NO;
    _paused = NO;
    // The frontend must stop its frame loop and call retro_unload_game /
    // retro_deinit after a game has actually been initialized.
}
@end
