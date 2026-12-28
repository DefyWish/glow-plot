import AppKit
import AVFoundation

// The recording and the keyboard use the same commands, input state, graphs and controls.
extension Desk {
    func beginDemo() throws {
        panel.muted=true
        submit("glow amber")
        submit("glow damaged")
        submit("cd Orbit")
        guard !failure else {throw Issue(message)}
        previous="ls"
        fileIndex=entries.firstIndex{$0.label=="Coil.pdb"} ?? 0
    }
    func demonstration(_ i:Int) throws -> NSBitmapImageRep {
        if let t=film,t.playing {
            t.frame=min(t.frame+1,t.stop)
            if t.frame==t.stop {t.playing=false}
        }
        func type(_ start:Int,_ text:String,_ step:Int=2) {
            let j=i-start
            if j>=0 && j%step==0 && j/step<text.count {insert(String(text[text.index(text.startIndex,offsetBy:j/step)]))}
        }
        type(18,"open Coil.pdb")
        type(115,"md Coil.pdb A.xtc B.dcd C.xtc")
        type(535,"metrics Run.csv")
        type(597,"open Run.csv")
        type(652,"plot line A C")
        type(716,"export console Plot.png",1)
        switch i {
        case 51,183,575,630,690,751:key("return")
        case 113,592:key("esc")
        case 277,452:function(7)
        case 303:key("3")
        case 352:insert("2")
        case 401,432:insert(" ")
        case 410,416,422:key("right")
        case 475:key("2")
        case 497:insert("0")
        default:break
        }
        if (56..<110).contains(i),let t=film {t.yaw=1.1*(1-cos(Double(i-56)*Double.pi/54))}
        guard !failure else {throw Issue("Frame \(i): "+message)}
        if i==51 && film?.stop != 0 {throw Issue("PDB")}
        if i==183 && film?.tracks.count != 3 {throw Issue("Import")}
        if i==303 && theme != .green {throw Issue("Green phosphor")}
        if i==352 && film?.single != 1 {throw Issue("Solo")}
        if i==475 && theme != .red {throw Issue("Red phosphor")}
        if i==497 && film?.single != nil {throw Issue("Compare")}
        if i==690 && page != .graph {throw Issue("Plot")}
        if i==751 && !fm.fileExists(atPath:url("Plot.png").path) {throw Issue("Export")}
        glass.captureTime=Double(i)/25
        panel.tick()
        let image=glass.printCRT(screen(),style)
        let seconds=i/25
        panel.tapeClock=String(format:"0000%02d",seconds)
        return withPanel(image,panel)
    }
}

extension Application {
    func recordDemo(_ url:URL) throws {
        let d=desk!, start=ProcessInfo.processInfo.systemUptime
        guard url.pathExtension=="mp4",!FileManager.default.fileExists(atPath:url.path) else {throw Issue("Choose a new .mp4 path")}
        try d.beginDemo()
        let width=2112,height=1152
        let writer=try AVAssetWriter(outputURL:url,fileType:.mp4)
        let options:[String:Any]=[
            AVVideoCodecKey:AVVideoCodecType.h264, AVVideoWidthKey:width, AVVideoHeightKey:height,
            AVVideoColorPropertiesKey:[AVVideoColorPrimariesKey:AVVideoColorPrimaries_ITU_R_709_2,
              AVVideoTransferFunctionKey:AVVideoTransferFunction_ITU_R_709_2,AVVideoYCbCrMatrixKey:AVVideoYCbCrMatrix_ITU_R_709_2],
            AVVideoCompressionPropertiesKey:[AVVideoAverageBitRateKey:15_000_000,AVVideoMaxKeyFrameIntervalKey:50,
              AVVideoProfileLevelKey:AVVideoProfileLevelH264HighAutoLevel]]
        let track=AVAssetWriterInput(mediaType:.video,outputSettings:options)
        let pix=AVAssetWriterInputPixelBufferAdaptor(assetWriterInput:track,sourcePixelBufferAttributes:[
            kCVPixelBufferPixelFormatTypeKey as String:kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String:width,kCVPixelBufferHeightKey as String:height,
            kCVPixelBufferCGImageCompatibilityKey as String:true,kCVPixelBufferCGBitmapContextCompatibilityKey as String:true])
        writer.add(track);writer.shouldOptimizeForNetworkUse=true
        guard writer.startWriting() else {throw writer.error ?? Issue("Encoder unavailable")}
        writer.startSession(atSourceTime:.zero)
        guard let pool=pix.pixelBufferPool else {throw Issue("Pixel pool unavailable")}
        let color=CGColorSpaceCreateDeviceRGB()
        for i in 0..<800 {
            try autoreleasepool {
                let console=try d.demonstration(i)
                while !track.isReadyForMoreMediaData {
                    if writer.status != .writing {throw writer.error ?? Issue("Encoder stopped")}
                    Thread.sleep(forTimeInterval:0.005)
                }
                var b:CVPixelBuffer?
                guard CVPixelBufferPoolCreatePixelBuffer(nil,pool,&b)==kCVReturnSuccess,let buffer=b else {throw Issue("Pixel allocation failed")}
                CVPixelBufferLockBaseAddress(buffer,[])
                let context=CGContext(data:CVPixelBufferGetBaseAddress(buffer),width:width,height:height,bitsPerComponent:8,
                    bytesPerRow:CVPixelBufferGetBytesPerRow(buffer),space:color,bitmapInfo:CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)!
                context.interpolationQuality = .high
                context.draw(console.cgImage!,in:CGRect(x:0,y:0,width:width,height:height))
                CVPixelBufferUnlockBaseAddress(buffer,[])
                if !pix.append(buffer,withPresentationTime:CMTime(value:Int64(i),timescale:25)) {throw writer.error ?? Issue("Frame append failed")}
            }
            if i%100==0 {print(i,"/ 800",Int(ProcessInfo.processInfo.systemUptime-start),"s");fflush(stdout)}
        }
        track.markAsFinished()
        let finished=DispatchSemaphore(value:0)
        writer.finishWriting {finished.signal()}
        finished.wait()
        guard writer.status == .completed else {throw writer.error ?? Issue("Recording failed")}
        print("PASS   800 frames at 25 fps / "+url.path)
    }
}
