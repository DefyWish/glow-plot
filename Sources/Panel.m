#import "Glow.h"
static NSColor *ink(unsigned hex,CGFloat alpha){
    return [NSColor colorWithSRGBRed:(hex>>16)/255. green:((hex>>8)&255)/255. blue:(hex&255)/255. alpha:alpha];
}
static NSRect circle(double x,double y,double r){return NSMakeRect(x-r,y-r,r*2,r*2);}
static void disk(double x,double y,double r,NSColor *color){
    [color setFill];[[NSBezierPath bezierPathWithOvalInRect:circle(x,y,r)] fill];
}
static void line(double x,double y,double u,double v,double w,NSColor *color){
    NSBezierPath *p=[NSBezierPath bezierPath]; p.lineWidth=w;
    [p moveToPoint:NSMakePoint(x,y)];[p lineToPoint:NSMakePoint(u,v)];[color setStroke];[p stroke];
}
static void label(NSString *s,double x,double y,NSString *font,double size,NSColor *color){
    NSDictionary *attrs=@{NSFontAttributeName:[NSFont fontWithName:font size:size]?:[NSFont systemFontOfSize:size],NSForegroundColorAttributeName:color};
    NSSize t=[s sizeWithAttributes:attrs];[s drawAtPoint:NSMakePoint(x-t.width/2,y-t.height/2) withAttributes:attrs];
}
static void gradient(double x,double y,double r,unsigned inner,unsigned outer){
    NSGradient *g=[[NSGradient alloc]initWithStartingColor:ink(inner,1) endingColor:ink(outer,1)];
    [g drawInBezierPath:[NSBezierPath bezierPathWithOvalInRect:circle(x,y,r)] relativeCenterPosition:NSMakePoint(-.23,-.32)];
}
static NSImage *glass(int radius,uint32_t seed){
    int n=radius*4;
    NSBitmapImageRep *map=[[NSBitmapImageRep alloc]initWithBitmapDataPlanes:NULL pixelsWide:n pixelsHigh:n
        bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSDeviceRGBColorSpace
        bytesPerRow:0 bitsPerPixel:32];
    unsigned char *data=map.bitmapData;
    NSInteger stride=map.bytesPerRow;
    double phase=seed*.91;
    for(int j=0;j<n;j++)for(int i=0;i<n;i++){
        double x=(i+.5)/2-radius,y=(j+.5)/2-radius,r=hypot(x,y)/radius;
        unsigned char *p=data+j*stride+i*4;
        if(r>1){memset(p,0,4);continue;}
        seed=seed*1664525u+1013904223u;
        double noise=(seed>>16)/65535., rim=pow(r,14);
        double haze=sin(x*.13+phase+sin(y*.1))+cos(y*.24+sin(x*.23+phase));
        double v=8+5*haze+34*(noise-.5)-rim*(130-48*y/radius);
        if(noise>.993-rim*.025)v=55+((seed>>8)&63);
        if(noise<.025)v-=65;
        int alpha=MIN(225,fabs(v));
        p[0]=v>0?alpha:alpha/20;
        p[1]=v>0?alpha*.95:alpha/20;
        p[2]=v>0?alpha*.84:alpha/24;
        p[3]=alpha;
    }
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext=[NSGraphicsContext graphicsContextWithBitmapImageRep:map];
    [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(0,0,n,n)] addClip];
    for(int i=0;i<radius/3;i++){
        seed=seed*1664525u+1013904223u;
        double x=(seed>>24)*n/256.,y=((seed>>16)&255)*n/256.;
        double a=phase+((seed>>8)&7)*.47,len=4+(seed&31);
        line(x,y,x+len*cos(a),y+len*sin(a),.9,ink(0xe1dfd4,.08+(seed&3)*.024));
    }
    [NSGraphicsContext restoreGraphicsState];
    NSImage *dust=[[NSImage alloc]initWithSize:NSMakeSize(radius*2,radius*2)];
    [dust addRepresentation:map];
    return dust;
}

// All mount dimensions are in the same 470 × 941 panel coordinates.
static void crop(NSImage *face,NSRect target,double x,double y,double w,double h,CGFloat alpha) {
    [face drawInRect:target fromRect:NSMakeRect(x,941-y-h,w,h)
           operation:NSCompositingOperationSourceOver fraction:alpha respectFlipped:YES hints:nil];
}
static void castShade(NSBezierPath *p,CGFloat blur,CGFloat y){
    [NSGraphicsContext saveGraphicsState];
    NSShadow *s=[NSShadow new]; s.shadowOffset=NSMakeSize(1,-y);s.shadowBlurRadius=blur;
    s.shadowColor=ink(0,.89);[s set];[ink(0x141411,1) setFill];[p fill];[NSGraphicsContext restoreGraphicsState];
}
static void screw(double x,double y,double r,double a){
    disk(x,y+1,r+.6,ink(0,.65));gradient(x,y,r,0xe2daca,0x211d17);
    double u=r*.78*cos(a),v=r*.78*sin(a);
    line(x-u,y-v+1,x+u,y+v+1,r*.26,ink(0xf5e3c7,.33));
    line(x-u,y-v,x+u,y+v,r*.32,ink(0x15120e,.95));
}
static void plate(NSImage *face,double x,double y,NSString *title,BOOL en){
    NSRect dst=NSMakeRect(x-52,y-16,104,32);
    NSBezierPath *p=[NSBezierPath bezierPathWithRoundedRect:dst xRadius:6 yRadius:6];
    castShade(p,6,4);
    [NSGraphicsContext saveGraphicsState];[p addClip];
    crop(face,dst,71,128,120,32,1);
    for(int j=0;j<5;j++)crop(face,NSMakeRect(x-36+j*14.4,y-11,14.6,22),89,134,11,18,1);
    label(title,x,y+(en?1.7:0),en?@"DINCondensed-Bold":@"STFangsong",
          en?(title.length>6?17:20):22.5,ink(0xffffff,.97));
    [NSGraphicsContext restoreGraphicsState];
}
static void mount(NSImage *face,NSImage *paint,BOOL en){
    // Original outer lip and fastening screws; only enamel is tiled in the centre.
    NSRect r=NSMakeRect(0,0,470,941);
    crop(face,r,0,0,470,941,1);crop(paint,r,0,0,470,941,.55);
    [NSGraphicsContext saveGraphicsState];
    NSRectClip(NSMakeRect(5,5,460,930));
    for(int j=0;j<6;j++)for(int i=0;i<10;i++){
        NSRect part=NSMakeRect(5+46*i,5+161*j,46.2,161.2);
        crop(paint,part,12+(i*7+j*3)%9,366+(17*i+j*13)%34,35,160,1);
    }
    // Mottled finish underneath the controls, with the wear concentrated at the edges.
    for(int i=0;i<2;i++){
        double x=i?435:5;
        for(int j=0;j<3;j++)crop(face,NSMakeRect(x,290+j*169,30,170),i?434:5,382,30,170,.40);
    }
    for(int j=0;j<2;j++)for(int i=0;i<2;i++) {
        double x=i?431:4,y=j?897:4;
        double cx=i?447:22,cy=j?918:21;
        [NSGraphicsContext saveGraphicsState];
        [[NSBezierPath bezierPathWithOvalInRect:circle(cx,cy,13.8)] addClip];
        crop(face,NSMakeRect(x,y,35,39),x,y,35,39,.96);
        [NSGraphicsContext restoreGraphicsState];
    }
    for(int i=0;i<5;i++)crop(face,NSMakeRect(40+78*i,916,78,21),136,916,78,21,.52);
    [NSGraphicsContext restoreGraphicsState];

    // Fine specks of exposed undercoat and dust in the recessed lettering.
    uint32_t seed=1987;
    for(int j=0;j<5200;j++){
        seed=seed*1664525u+1013904223u;
        double x=4+(seed%461),y=4+((seed>>12)%932);
        double d=j%27==0?1.4:.74;
        line(x,y,x+d,y-.35*d,d,ink(j%2?0x0b100e:0xe6d5ac,j%27==0?.24:.13));
    }
    NSBezierPath *rim=[NSBezierPath bezierPathWithOvalInRect:circle(235,216,205)];
    castShade(rim,13,8);
    [NSGraphicsContext saveGraphicsState];[rim addClip];
    // Two halves cut from the same casting keep the bezel continuous at the foot.
    crop(face,NSMakeRect(30,11,410,410),70,306,320,320,1);
    [NSGraphicsContext saveGraphicsState];
    NSBezierPath *patch=[NSBezierPath bezierPath];
    [patch moveToPoint:NSMakePoint(235,216)];
    [patch lineToPoint:NSMakePoint(147,426)];[patch lineToPoint:NSMakePoint(323,426)];
    [patch closePath];[patch addClip];
    CGContextRef ctx=NSGraphicsContext.currentContext.CGContext;
    CGContextTranslateCTM(ctx,0,432);CGContextScaleCTM(ctx,1,-1);
    crop(face,NSMakeRect(30,11,410,410),70,306,320,320,1);
    [NSGraphicsContext restoreGraphicsState];
    screw(235,25,8.2,.54);screw(235,407,8.2,1.94);
    [NSGraphicsContext restoreGraphicsState];
    disk(235,216,177,ink(0x121110,1));
    disk(235,216,174,ink(0x060806,1));

    NSArray *names=en?@[@"ZOOM",@"MODE",@"LIGHT",@"GRID",@"HOLD",@"LANG"]:@[@"倍率",@"选择",@"亮度",@"网格",@"锁定",@"语言"];
    for(int i=0;i<3;i++){
        plate(face,81+154*i,650,names[i],en);
        plate(face,81+154*i,695,names[i+3],en);
        disk(81+154*i,729,17.5,ink(0,.48));
        gradient(81+154*i,728,16,0xaaa483,0x28231f);
    }
    NSBezierPath *clock=[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(27,826,416,96) xRadius:11 yRadius:11];
    castShade(clock,7,4);
    [NSGraphicsContext saveGraphicsState];[clock addClip];
    crop(face,NSMakeRect(27,826,416,96),29,631,416,96,1);
    [ink(0x0e0b08,1) setFill];NSRectFill(NSMakeRect(41,837,387,73));
    [NSGraphicsContext restoreGraphicsState];
}
static void dialMarks(double x,double y,double radius,NSArray *names,BOOL en) {
    BOOL mode=radius>50;
    int n=(int)names.count-1;
    double inset=mode?M_PI/12:0,delta=(M_PI-2*inset)/n;
    NSColor *white=ink(0xf3f0e3,.95);
    for(int i=0;i<=n*4;i++){
        double a=M_PI+inset+delta*i/4,c=cos(a),s=sin(a);
        double r=radius+(i%4==0?16:10);
        line(x+(radius+5)*c,y+(radius+5)*s,x+r*c,y+r*s,i%4==0?2.6:1.3,white);
        if(i%4==0){
            double u=x+c*(mode?99:63),v=y+s*(mode?95:62);
            NSString *title=names[i/4];
            NSString *font=(en || !mode)?@"DINCondensed-Bold":@"STFangsong";
            CGFloat size=mode?(en?18:19):16;
            label(title,u+.6,v+1.5,font,size,ink(0,.64));label(title,u,v,font,size,white);
        }
    }
}
static void knob(double x,double y,CGFloat r,CGFloat angle) {
    [NSGraphicsContext saveGraphicsState];
    CGContextRef ctx=NSGraphicsContext.currentContext.CGContext;
    CGContextTranslateCTM(ctx,x,y);CGContextScaleCTM(ctx,r/60,r/60);
    castShade([NSBezierPath bezierPathWithOvalInRect:circle(0,2,61)],10,6);
    gradient(0,2,61,0x555348,0x11100e);
    gradient(0,-2,58,0x48433a,0x171512);
    for(int j=0;j<54;j++){
        double a=j*M_PI/27+angle,c=cos(a),s=sin(a),lit=.19-.105*s-.075*c;
        line(45*c,45*s-3,57*c,57*s,3.2,ink(0x050505,.91));
        line(45*c-2*s,45*s+2*c-3,56*c-2*s,56*s+2*c,1.7,ink(0xc0b8a4,lit));
    }
    gradient(0,-4,49,0x757266,0x0b0b0a);
    disk(0,-4,46,ink(0x151311,1));gradient(0,-4,44,0x393733,0x181714);
    disk(0,-4,32,ink(0x484337,.37));disk(0,-4,31,ink(0x1a1916,.88));
    gradient(0,-4,29,0x36332e,0x1c1b19);
    double c=cos(angle),s=sin(angle);
    line(24*c,24*s-4,50*c,50*s-4,7.8,ink(0,.6));
    line(24*c,24*s-4,50*c,50*s-4,4.7,ink(0xfff9e7,.98));
    disk(38*c,38*s-4,1.5,ink(0x7a6e50,.24));
    [NSGraphicsContext restoreGraphicsState];
}

@implementation Instruments {
    NSImage *_staticPanel,*_clockFace,*_dust,*_after;
    NSString *_clockText;
    NSDateFormatter *_time;
    NSSound *_sound;
    CGFloat _lamp[3],_lever[3],_dial[3],_fade;
    BOOL _testing;
}
@synthesize signalImage=_signalImage;
@synthesize english=_english;
- (void)setEnglish:(BOOL)value {
    if (_english!=value) { _english=value; _staticPanel=nil; self.needsDisplay=YES; }
}
-(BOOL)isFlipped{return YES;}
-(BOOL)isOpaque{return YES;}
-(instancetype)initWithFrame:(NSRect)frame {
    if(!(self=[super initWithFrame:frame]))return nil;
    _testing=[NSProcessInfo.processInfo.arguments containsObject:@"--verify"] || [NSProcessInfo.processInfo.arguments containsObject:@"--record-demo"];
    _dust=glass(172,73);
    _time=[NSDateFormatter new];_time.locale=[NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];_time.dateFormat=@"HHmmss";
    if(!_testing) _sound=[[NSSound alloc]initWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"click" ofType:@"wav"] byReference:NO];
    _sound.volume=.16;
    _english=!_testing && [NSUserDefaults.standardUserDefaults boolForKey:@"english"];
    _muted=!_testing && [NSUserDefaults.standardUserDefaults boolForKey:@"mute"];
    _brightness=3;_dial[2]=.75;
    return self;
}
-(void)click {
    if(!_muted&&!_testing){[_sound stop];[_sound play];}
    self.needsDisplay=YES;
}
-(void)toggle:(NSInteger)i{
    if(i==1){_english=!_english;_staticPanel=nil;}
    if(i==2)_muted=!_muted;
    if(!_testing){
        [NSUserDefaults.standardUserDefaults setBool:_english forKey:@"english"];
        [NSUserDefaults.standardUserDefaults setBool:_muted forKey:@"mute"];
    }
    [self click];
}
-(void)setSignalImage:(NSImage *)signalImage {
    if(_signalImage==signalImage)return;
    _after=_brightness&&(_testing||!NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion)?_signalImage:nil;_signalImage=signalImage;
    _fade=_after?.26:0;self.needsDisplay=YES;
}
-(void)tick{
    BOOL redraw=NO;
    if(_fade>0){_fade*=.61;if(_fade<.008){_fade=0;_after=nil;}redraw=YES;}
    for(int i=0;i<3;i++){
        BOOL on=i==0?_grid:i==1?_held:_english;
        double target=i==0?_magnification/3.:i==1?_selector/5.:_brightness/4.;
        if(fabs(on-_lamp[i])>.001 || fabs(target-_dial[i])>.0001)redraw=YES;
        _lamp[i]+=(on-_lamp[i])*.34;_lever[i]+=(on-_lever[i])*.56;
        _dial[i]+=(target-_dial[i])*.51;
    }
    if(!self.hidden&&(redraw || ![(_tapeClock?:[_time stringFromDate:NSDate.date]) isEqualToString:_clockText]))self.needsDisplay=YES;
}
-(void)scope:(BOOL)snapshot {
    [NSGraphicsContext saveGraphicsState];
    [[NSBezierPath bezierPathWithOvalInRect:circle(235,216,172)] addClip];
    NSRect dst=circle(235,216,172);
    if(_brightness==0){
        gradient(235,216,173,0xd3d5ca,0x777f76);
    } else {
        gradient(235,216,173,0x333c35,0x121b19);
        for(int i=-7;i<=7;i++){
            double h=23*i;
            line(235+h,44,235+h,388,.8,ink(0xa8b698,.14));
            line(63,216+h,407,216+h,.8,ink(0xa8b698,.14));
        }
        for(int i=-35;i<=35;i++){
            double d=i*4.6,l=i%5?1.5:4;
            line(235+d,216-l,235+d,216+l,.8,ink(0xc5c59f,.5));
            line(235-l,216+d,235+l,216+d,.8,ink(0xc5c59f,.5));
        }
        double alpha=.1+_brightness*.225;
        if(_after && !snapshot)[_after drawInRect:dst fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:_fade*alpha respectFlipped:YES hints:nil];
        [_signalImage drawInRect:dst fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:alpha respectFlipped:YES hints:nil];
        for(int y=44;y<389;y+=2)line(63,y,407,y,.7,ink(0x030405,.24));
    }
    NSGradient *light=[[NSGradient alloc]initWithStartingColor:ink(0xfffee8,_brightness?.11:.26) endingColor:ink(0xfffff4,0)];
    [light drawFromCenter:NSMakePoint(161,115) radius:0 toCenter:NSMakePoint(161,115) radius:122 options:0];
    [_dust drawInRect:dst fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:.74 respectFlipped:YES hints:nil];
    [NSGraphicsContext restoreGraphicsState];
}
-(void)switchAt:(int)i snapshot:(BOOL)snap{
    double x=81+154*i, y=779;
    BOOL on=i==0?_grid:i==1?_held:_english;
    double lamp=snap?on:_lamp[i],level=snap?on:_lever[i];
    gradient(x,728,14,0x504e43,0x101111);
    if(lamp>.008){
        unsigned color=i==0?0x93e843:i==1?0xffad32:0xe0ede4;
        [NSGraphicsContext saveGraphicsState];
        NSShadow *light=[NSShadow new];light.shadowColor=ink(color,lamp);light.shadowBlurRadius=8;light.shadowOffset=NSZeroSize;[light set];
        disk(x,728,11.7,ink(color,lamp*.78));disk(x-1,727,6.6,ink(0xffffce,.45*lamp));
        [NSGraphicsContext restoreGraphicsState];
    }
    NSBezierPath *p=[NSBezierPath bezierPath];
    for(int j=0;j<6;j++){
        NSPoint q=NSMakePoint(x+31*cos(j*M_PI/3),y+31*sin(j*M_PI/3));
        if(j)[p lineToPoint:q];else [p moveToPoint:q];
    }
    [p closePath];castShade(p,7,5);
    [[[NSGradient alloc]initWithStartingColor:ink(0x978e7d,1) endingColor:ink(0x3c372f,1)]drawInBezierPath:p angle:90];
    [ink(0x282722,.8)setStroke];[p stroke];
    gradient(x,y,22,0x171612,0x797164);gradient(x,y,20,0x918776,0x302b26);
    disk(x,y,16,ink(0x131311,1));
    double end=y+27-level*51;
    NSBezierPath *lever=[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(x-11,MIN(end,y)-8,22,fabs(end-y)+18) xRadius:9 yRadius:9];
    castShade(lever,5,3);
    NSGradient *steel=[[NSGradient alloc]initWithColors:@[ink(0x494640,1),ink(0x998f81,1),ink(0x716a60,1),ink(0x35312c,1)]];
    [steel drawInBezierPath:lever angle:0];gradient(x,end,11.8,0x948c7e,0x474137);
}
-(NSImage *)bakedPlate{
    NSImage *face=[NSImage imageNamed:@"console"],*paint=[NSImage imageNamed:@"enamel"];
    BOOL en=_english;
    return [NSImage imageWithSize:NSMakeSize(470,941) flipped:YES drawingHandler:^BOOL(NSRect r){
        mount(face,paint,en);
        dialMarks(74,585,38,@[@"1",@"2",@"4",@"8"],YES);
        dialMarks(235,544,58,en?@[@"AUTO",@"TRACE",@"DIST",@"STAT",@"CUR",@"FILE"]:@[@"自动",@"波形",@"分布",@"统计",@"定位",@"文件"],en);
        dialMarks(396,585,38,@[@"0",@"1",@"2",@"3",@"4"],YES);
        return YES;
    }];
}
-(void)drawRect:(NSRect)dirty {[self drawPanel:self.bounds snapshot:NO];}
-(void)renderPanel:(NSRect)rect {[self drawPanel:rect snapshot:YES];}
-(void)drawPanel:(NSRect)bounds snapshot:(BOOL)snap{
    [ink(0x1d2927,1)setFill];NSRectFill(bounds);
    CGFloat k=MIN(bounds.size.width/470.,bounds.size.height/941.);if(k<=0)return;
    [NSGraphicsContext saveGraphicsState];
    NSAffineTransform *t=[NSAffineTransform transform];
    [t translateXBy:NSMidX(bounds)-235*k yBy:NSMidY(bounds)-470.5*k];[t scaleBy:k];[t concat];
    NSGraphicsContext.currentContext.imageInterpolation=NSImageInterpolationHigh;
    if(!_staticPanel)_staticPanel=[self bakedPlate];
    [_staticPanel drawInRect:NSMakeRect(0,0,470,941) fromRect:NSZeroRect operation:NSCompositingOperationCopy fraction:1 respectFlipped:YES hints:nil];
    [self scope:snap];
    knob(74,585,38,M_PI*(1+(snap?_magnification/3.:_dial[0])));
    knob(235,544,58,M_PI*(1+1./12.+5./6.*(snap?_selector/5.:_dial[1])));
    knob(396,585,38,M_PI*(1+(snap?_brightness/4.:_dial[2])));
    NSString *time=_tapeClock?:[_time stringFromDate:NSDate.date];
    if(![time isEqualToString:_clockText]){_clockText=time;_clockFace=glowClock(time);}
    [_clockFace drawInRect:NSMakeRect(45,840,380,68) fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
    for(int i=0;i<3;i++)[self switchAt:i snapshot:snap];
    [NSGraphicsContext restoreGraphicsState];
}
@end
