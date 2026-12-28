#import <Cocoa/Cocoa.h>

// Coordinates are in the plane of a bent-wire cathode. The drawing is
// y-down, centered on the tube axis, with the two ends left open where visible.
static NSBezierPath *wire(int digit) {
    NSBezierPath *p=[NSBezierPath bezierPath];
    p.lineCapStyle=NSLineCapStyleRound;
    p.lineJoinStyle=NSLineJoinStyleRound;
#define M(x,y) [p moveToPoint:NSMakePoint(x,y)]
#define L(x,y) [p lineToPoint:NSMakePoint(x,y)]
#define C(a,b,c,d,x,y) [p curveToPoint:NSMakePoint(x,y) controlPoint1:NSMakePoint(a,b) controlPoint2:NSMakePoint(c,d)]
    switch(digit) {
        case 0:
            M(0,22); C(-10,22,-12,12,-12,0); C(-12,-12,-10,-22,0,-22);
            C(10,-22,12,-12,12,0); C(12,12,10,22,0,22); break;
        case 1:
            M(-8,-13); L(2,-22); L(2,22); break;
        case 2:
            M(-12,-12); C(-11,-26,12,-26,12,-12); C(12,-4,5,3,-12,21);
            C(-12,22,-11,22,-10,22); L(12,22); break;
        case 3:
            M(-11,-21); L(11,-21); L(-4,-3);
            C(6,-6,12,1,12,9); C(12,24,-8,27,-12,13); break;
        case 4:
            M(6,22); L(6,-22); L(-14,9); L(13,9); break;
        case 5:
            M(11,-21); L(-9,-21); L(-11,0); C(-3,-9,12,-5,12,9);
            C(12,24,-7,27,-12,13); break;
        case 6:
            M(9,-22); C(-1,-13,-12,-2,-12,9); C(-12,26,12,27,12,9);
            C(12,-6,-5,-9,-11,3); break;
        case 7:
            M(-12,-21); L(12,-21); C(4,-8,-4,6,-5,22); break;
        case 8:
            M(0,-2); C(-17,-10,-11,-22,0,-22); C(11,-22,17,-10,0,-2);
            C(-21,8,-11,22,0,22); C(11,22,21,8,0,-2); break;
        case 9:
            M(-9,22); C(1,13,12,2,12,-9); C(12,-26,-12,-27,-12,-9);
            C(-12,6,5,9,11,-3); break;
    }
#undef M
#undef L
#undef C
    return p;
}

static NSColor *color(unsigned rgb, CGFloat alpha){
    return [NSColor colorWithSRGBRed:(rgb>>16)/255. green:((rgb>>8)&255)/255. blue:(rgb&255)/255. alpha:alpha];
}
static void stroke(NSBezierPath *p,CGFloat width,unsigned rgb,CGFloat opacity){
    p.lineWidth=width; [color(rgb,opacity) setStroke];[p stroke];
}
static void emit(NSBezierPath *p,CGFloat intensity) {
    // Orange discharge extends outside a much narrower bright filament.
    stroke(p,12,0xe63603,.044*intensity);
    stroke(p,8,0xff4305,.10*intensity);
    stroke(p,5,0xff4902,.25*intensity);
    stroke(p,3.1,0xff6206,.67*intensity);
    stroke(p,1.95,0xff9008,intensity);
    stroke(p,1.05,0xffe698,intensity);
}
static NSBezierPath *anode(void) {
    NSBezierPath *mesh=[NSBezierPath bezierPath];
    const CGFloat r=3.45, h=r*.8660254;
    for(int i=-6;i<=6;i++)for(int j=-6;j<=6;j++){
        CGFloat x=i*1.5*r, y=(2*j+(i&1))*h;
        [mesh moveToPoint:NSMakePoint(x-r/2,y-h)];
        [mesh lineToPoint:NSMakePoint(x+r/2,y-h)];
        [mesh lineToPoint:NSMakePoint(x+r,y)];
        [mesh lineToPoint:NSMakePoint(x+r/2,y+h)];
    }
    return mesh;
}
static void tube(int digit,int position) {
    [NSGraphicsContext saveGraphicsState];
    NSBezierPath *bulb=[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(-22,-31,44,62) xRadius:18 yRadius:14];
    [bulb addClip];
    NSGradient *glass=[[NSGradient alloc]initWithColors:@[color(0x060605,1),color(0x24150e,1),color(0x130e0b,1),color(0x24160d,1),color(0x070605,1)]];
    [glass drawInRect:NSMakeRect(-22,-31,44,62) angle:0];
    for(int j=-1;j<=1;j+=2){
        NSBezierPath *rail=[NSBezierPath bezierPath];
        [rail moveToPoint:NSMakePoint(j*16.5,-27)];[rail lineToPoint:NSMakePoint(j*16.5,27)];
        stroke(rail,1.2,0x080504,1);stroke(rail,.45,0xc48656,.54);
    }
    // Offset the stack a fraction of a point to give the dark wires depth.
    for(int i=0;i<10;i++){
        if(i==digit)continue;
        NSBezierPath *cold=wire(i);
        NSAffineTransform *offset=[NSAffineTransform transform];
        [offset translateXBy:(position-2.5)*i*.048 yBy:.21*i];
        [cold transformUsingAffineTransform:offset];
        stroke(cold,1.05,0x080503,.95);stroke(cold,.56,0xc76628,.47);
    }
    NSBezierPath *hot=wire(digit);
    emit(hot,1.);
    stroke(anode(),.45,0x120e08,.38);
    // Diffusion in front of the mesh keeps the figure legible at 1x.
    stroke(hot,1.05,0xffdb73,.58);
    stroke(bulb,2.8,0x000000,.56);
    [NSGraphicsContext restoreGraphicsState];
}
NSImage *glowClock(NSString *digits) {
    return [NSImage imageWithSize:NSMakeSize(380,68) flipped:YES drawingHandler:^BOOL(NSRect r){
        [color(0x0c0a08,1)setFill];
        [[NSBezierPath bezierPathWithRoundedRect:r xRadius:8 yRadius:8]fill];
        CGContextRef ctx=NSGraphicsContext.currentContext.CGContext;
        for(int i=0;i<6;i++){
            CGContextSaveGState(ctx);
            CGContextTranslateCTM(ctx,32+53*i+27*(i/2),34);
            tube([digits characterAtIndex:i]-'0',i);
            CGContextRestoreGState(ctx);
        }
        for(int i=0;i<2;i++)for(int j=0;j<2;j++){
            NSBezierPath *pin=[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(122.8+133*i,22.8+18*j,4.4,4.4)];
            emit(pin,.85);
        }
        return YES;
    }];
}
