import AppKit
import MetalKit

func tidy(_ s:String) -> String {
    s.replacingOccurrences(of:"\r",with:" ").replacingOccurrences(of:"\n",with:" ").replacingOccurrences(of:"\t",with:" ")
}
func cells(_ s:String) -> Int { s.reduce(0){$0+($1.isASCII ? 1:2)} }
func short(_ s:String,_ limit:Int) -> String {
    if limit<2 {return ""}
    if cells(s)<=limit {return s}
    var left=limit-2,out=""
    for ch in s {
        left -= ch.isASCII ? 1:2
        if left<0 {break}
        out.append(ch)
    }
    return out+".."
}
func hex(_ rgb:Int) -> NSColor {
    NSColor(srgbRed:Double(rgb>>16)/255,green:Double((rgb>>8)&255)/255,blue:Double(rgb&255)/255,alpha:1)
}
struct Canvas {
    let bg,red,gold,green,white,dim,lineColor:NSColor
    let theme:Theme
    init(_ theme:Theme) {
        self.theme=theme
        let base=hex(0x393735)
        bg=base
        if theme == .color {
            red=hex(0xff5943);gold=hex(0xffbd46);green=hex(0x95ee98);white=hex(0xffefd3)
            dim=hex(0xb9b8a7);lineColor=hex(0x938978)
        } else {
            let phosphor=hex(theme == .red ? 0xff5240 : theme == .green ? 0x60ff90 : 0xffb137)
            func tint(_ p:Double)->NSColor { base.blended(withFraction:p,of:phosphor)! }
            red=phosphor;gold=tint(0.95);green=tint(0.88);white=phosphor
            dim=tint(0.74);lineColor=tint(0.50)
        }
    }
    func text(_ s:String,_ x:Double,_ y:Double,_ color:NSColor,_ pt:Double=28,_ anchor:Double=0) {
        let f=NSFont(name:"GlowMonoSC-Bold",size:pt) ?? NSFont.monospacedSystemFont(ofSize:pt,weight:.medium)
        let attrs:[NSAttributedString.Key:Any]=[.font:f,.foregroundColor:color]
        let str=tidy(s) as NSString
        let w=anchor==0 ? 0 : str.size(withAttributes:attrs).width
        str.draw(at:NSPoint(x:(x-w*anchor).rounded(),y:y),withAttributes:attrs)
    }
    func fill(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ col:NSColor) {
        col.setFill();NSRect(x:x,y:y,width:w,height:h).fill()
    }
    func rect(_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ col:NSColor,_ thick:Double=2) {
        let path=NSBezierPath(rect:NSRect(x:x,y:y,width:w,height:h))
        col.setStroke();path.lineWidth=thick;path.stroke()
    }
    func line(_ x:Double,_ y:Double,_ u:Double,_ v:Double,_ col:NSColor,_ thick:Double=1.5,_ dotted:Bool=false) {
        let path=NSBezierPath(); path.move(to:NSPoint(x:x,y:y));path.line(to:NSPoint(x:u,y:v))
        if dotted {path.setLineDash([1.6,5],count:2,phase:0)}
        col.setStroke();path.lineWidth=thick;path.stroke()
    }
    func header(_ name:String,_ status:String) {
        let right=short(status,24)
        text(short(name,min(34,(850-cells(right)*14)/16)),74,69,red,32)
        text(right,950,70,gold,28,1)
        line(73,115,951,115,lineColor)
    }
    func hints(_ keys:[(String,String)]) {
        line(73,651,951,651,lineColor)
        let total=keys.reduce(0){$0+cells($1.0)+1+cells($1.1)}
        let pt=min(26.0,1580/Double(max(1,total))),cw=pt/2
        let space=(874-cw*Double(total))/Double(max(1,keys.count-1))
        var x=75.0
        for (k,s) in keys {
            text(k,x,670,gold,pt); x+=cw*Double(cells(k)+1)
            text(s,x,670,white,pt);x+=cw*Double(cells(s))+space
        }
    }
    func bitmap(_ draw:()->Void) -> NSBitmapImageRep {
        let img=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:2048,pixelsHigh:1536,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:8192,bitsPerPixel:32)!
        let g=NSGraphicsContext(bitmapImageRep:img)!.cgContext
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current=NSGraphicsContext(cgContext:g,flipped:true)
        g.translateBy(x:0,y:1536);g.scaleBy(x:2,y:-2)
        g.setShouldSmoothFonts(false)
        fill(0,0,1024,768,bg);draw()
        NSGraphicsContext.restoreGraphicsState()
        return img
    }
}

final class Glass {
    let gpu:MTLDevice,queue:MTLCommandQueue,filter:MTLComputePipelineState
    var input:MTLTexture?
    var captureTime:Double?
    init() throws {
        guard let device=MTLCreateSystemDefaultDevice(),let q=device.makeCommandQueue() else {throw Issue("Metal unavailable")}
        gpu=device;queue=q
        let shader=try String(contentsOf:Bundle.main.url(forResource:"CRT",withExtension:"metal")!,encoding:.utf8)
        let lib=try gpu.makeLibrary(source:shader,options:nil)
        filter=try gpu.makeComputePipelineState(function:lib.makeFunction(name:"crt")!)
    }
    func texture(_ image:NSBitmapImageRep) -> MTLTexture {
        let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:2048,height:1536,mipmapped:false)
        desc.usage = .shaderRead;desc.storageMode = .shared
        let t=gpu.makeTexture(descriptor:desc)!
        t.replace(region:MTLRegionMake2D(0,0,2048,1536),mipmapLevel:0,withBytes:image.bitmapData!,bytesPerRow:image.bytesPerRow)
        return t
    }
    func render(_ src:MTLTexture,_ dst:MTLTexture,_ style:Style,_ drawable:CAMetalDrawable?=nil,_ progress:Float=1) {
        guard let cmd=queue.makeCommandBuffer(),let e=cmd.makeComputeCommandEncoder() else {return}
        var params=SIMD4<Float>(Float((captureTime ?? ProcessInfo.processInfo.systemUptime).truncatingRemainder(dividingBy:240)),style == .damaged ? 1 : style == .worn ? 0.48 : 0,progress,0)
        e.setComputePipelineState(filter);e.setTexture(src,index:0);e.setTexture(dst,index:1)
        e.setBytes(&params,length:16,index:0)
        e.dispatchThreads(MTLSize(width:dst.width,height:dst.height,depth:1),threadsPerThreadgroup:MTLSize(width:16,height:16,depth:1))
        e.endEncoding()
        if let drawable {cmd.present(drawable)}
        cmd.commit()
        if drawable==nil {cmd.waitUntilCompleted()}
    }
    func printCRT(_ image:NSBitmapImageRep,_ style:Style) -> NSBitmapImageRep {
        let desc=MTLTextureDescriptor.texture2DDescriptor(pixelFormat:.rgba8Unorm,width:2048,height:1536,mipmapped:false)
        desc.usage = .shaderWrite;desc.storageMode = .shared
        let dest=gpu.makeTexture(descriptor:desc)!
        render(texture(image),dest,style)
        dest.getBytes(image.bitmapData!,bytesPerRow:image.bytesPerRow,from:MTLRegionMake2D(0,0,2048,1536),mipmapLevel:0)
        return image
    }
}
func withPanel(_ image:NSBitmapImageRep, _ panel:Instruments) -> NSBitmapImageRep {
    let out=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:2816,pixelsHigh:1536,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:32)!
    NSGraphicsContext.saveGraphicsState()
    let ctx=NSGraphicsContext(bitmapImageRep:out)!
    NSGraphicsContext.current=ctx
    ctx.cgContext.draw(image.cgImage!,in:CGRect(x:0,y:0,width:2048,height:1536))
    NSGraphicsContext.current=NSGraphicsContext(cgContext:ctx.cgContext,flipped:true)
    ctx.cgContext.translateBy(x:2048,y:1536)
    ctx.cgContext.scaleBy(x:1,y:-1)
    panel.renderPanel(CGRect(x:0,y:0,width:768,height:1536))
    NSGraphicsContext.restoreGraphicsState()
    return out
}
