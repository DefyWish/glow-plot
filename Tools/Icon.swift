import AppKit
// Draw the app's calibration plot at each macOS icon resolution.
func color(_ value:Int) -> NSColor {
    NSColor(srgbRed:Double(value>>16)/255,green:Double(value>>8&255)/255,blue:Double(value&255)/255,alpha:1)
}
for side in [16,32,128,256,512] {
    for scale in [1,2] {
        let n=side*scale
        let image=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:n,pixelsHigh:n,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:32)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current=NSGraphicsContext(bitmapImageRep:image)!
        let g=NSGraphicsContext.current!.cgContext
        g.scaleBy(x:Double(n)/1024,y:Double(n)/1024)
        func box(_ pad:Double,_ radius:Double,_ a:Int,_ b:Int) {
            let path=NSBezierPath(roundedRect:NSRect(x:pad,y:pad,width:1024-2*pad,height:1024-2*pad),xRadius:radius,yRadius:radius)
            NSGradient(starting:color(a),ending:color(b))!.draw(in:path,angle:90)
        }
        box(96,187,0x143d3b,0x7eb3a2)
        box(103,182,0x1e4945,0x478075)
        box(148,149,0x7da195,0x19332f)
        box(158,142,0x111917,0x191d1c)
        box(181,127,0x202922,0x353936)
        func stroke(_ x:Double,_ y:Double,_ a:Double,_ b:Double,_ w:Double,_ c:Int) {
            let p=NSBezierPath();p.move(to:NSPoint(x:x,y:y));p.line(to:NSPoint(x:a,y:b));p.lineWidth=w
            color(c).setStroke();p.stroke()
        }
        if n>32 {
            for i in 0...4 {
                let v=282+Double(i)*115
                stroke(v,282,v,745,4,0x51564a);stroke(282,v,745,v,4,0x51564a)
            }
        }
        let w=Double(n<64 ? 34:22)
        stroke(270,277,775,277,w,0xffc263)
        stroke(280,274,280,766,w,0xffc263)
        g.setShadow(offset:.zero,blur:22,color:color(0xff563b).cgColor)
        stroke(298,327,778,741,31,0xff674b)
        g.setShadow(offset:.zero,blur:22,color:color(0x68f39c).cgColor)
        for (x,y) in [(356,380),(548,560),(706,671)] {
            let r=NSRect(x:x-43,y:y-43,width:86,height:86)
            color(0xa2ffb2).setFill();r.fill()
            if n>=64 {color(0x283830).setFill();r.insetBy(dx:20,dy:20).fill()}
        }
        NSGraphicsContext.restoreGraphicsState()
        let tag=scale==2 ? "@2x":""
        try image.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:"build.noindex/Plot.iconset/icon_\(side)x\(side)\(tag).png"))
    }
}
