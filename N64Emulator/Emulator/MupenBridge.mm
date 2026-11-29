#import "MupenBridge.h"

// Integration boundary only.
// Add the official Mupen64Plus core + iOS-compatible Video, Audio,
// Input and RSP plugins before replacing this stub.
//
// The upstream core is plugin-based. A real frontend must initialize
// the core, initialize each plugin, open the ROM, attach plugins in
// the documented order (Video, Audio, Input, RSP), then execute.
// Do not call CoreDoCommand(EXECUTE) on the main/UI thread.

@implementation MupenBridge {
    BOOL _running;
    BOOL _paused;
}

- (BOOL)isRunning { return _running; }

- (BOOL)loadROMAtPath:(NSString *)path error:(NSError **)error {
    if (error) {
        *error = [NSError errorWithDomain:@"N64Emulator"
                                     code:1001
                                 userInfo:@{
            NSLocalizedDescriptionKey:
              @"Mupen64Plus core/plugins are not linked. This starter project cannot emulate yet."
        }];
    }
    return NO;
}

- (void)setButton:(N64Button)button pressed:(BOOL)pressed {
    // TODO: forward to the iOS input plugin on its serialized input queue.
}

- (void)setPaused:(BOOL)paused {
    _paused = paused;
    // TODO: send M64CMD_PAUSE / M64CMD_RESUME to initialized core.
}

- (void)stop {
    _running = NO;
    _paused = NO;
    // TODO: stop execution thread, close ROM, detach/shutdown plugins, shutdown core.
}
@end
