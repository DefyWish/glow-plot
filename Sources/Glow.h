#import <Cocoa/Cocoa.h>
NSImage * _Nonnull glowClock(NSString * _Nonnull digits);
@interface Instruments : NSView
@property(nonatomic,copy,nullable) NSString *tapeClock;
@property(nonatomic) BOOL english, muted, grid, held;
@property(nonatomic) NSInteger selector, magnification, brightness;
@property(nonatomic,strong,nonnull) NSImage *signalImage;
-(void)toggle:(NSInteger)which;
-(void)click;
-(void)tick;
-(void)renderPanel:(NSRect)rect;
@end
void GlowTrace(CGContextRef _Nonnull ctx, const float * _Nonnull xyz, const uint8_t * _Nonnull links, int n,
               double x, double y, double scale, double yaw, double pitch, double radius,
               BOOL large, NSColor * _Nonnull light, NSColor * _Nonnull background);
void * _Nullable glowXTCOpen(const char * _Nonnull filename);
int glowXTCFrame(void * _Nonnull stream, int64_t offset, int n, float * _Nonnull xyz, float * _Nonnull ps);
void glowXTCClose(void * _Nonnull stream);
