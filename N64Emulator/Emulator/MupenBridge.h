#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

NS_ASSUME_NONNULL_BEGIN

typedef NS_ENUM(NSInteger, N64Button) {
    N64ButtonUp, N64ButtonDown, N64ButtonLeft, N64ButtonRight,
    N64ButtonA, N64ButtonB,
    N64ButtonCUp, N64ButtonCDown, N64ButtonCLeft, N64ButtonCRight,
    N64ButtonStart, N64ButtonZ, N64ButtonL, N64ButtonR
};

@interface MupenBridge : NSObject
@property(nonatomic, readonly, getter=isRunning) BOOL running;
@property(nonatomic, readonly, getter=isPaused) BOOL paused;
@property(nonatomic, copy, nullable) void (^videoFrameHandler)(UIImage *frame);
- (BOOL)loadROMAtPath:(NSString *)path error:(NSError **)error;
- (void)runFrame;
- (void)setButton:(N64Button)button pressed:(BOOL)pressed;
- (void)setAnalogX:(int16_t)x y:(int16_t)y;
- (void)setPerformancePreset:(NSInteger)preset;
- (double)lastFrameTimeMilliseconds;
- (BOOL)saveStateToPath:(NSString *)path error:(NSError **)error;
- (BOOL)loadStateFromPath:(NSString *)path error:(NSError **)error;
- (void)setPaused:(BOOL)paused;
- (void)stop;
@end

NS_ASSUME_NONNULL_END
