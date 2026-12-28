import AppKit
import simd

final class Molecular {
    let tracks:[Track]
    let stop:Int
    let synthetic:Bool
    var frame=0,playing=false,grid=true,solo:Int?
    var yaw=0.0,pitch=0.0,spin=true
    var oldEnglish=false,oldTheme=Theme.color,oldStyle=Style.damaged
    var previousScope=(0,0,3,false)
    var previousImage:NSImage?
    var sound:NSSound?
    var origin=ProcessInfo.processInfo.systemUptime
    var history=[[[Double]]]()
    var limits=[(Double,Double)]()
    let radius:Double
    init(_ tracks:[Track],synthetic:Bool=false) {
        self.tracks=tracks;self.synthetic=synthetic
        stop=tracks[0].frames.count-1
        radius=max(1.5,Double(tracks.map{$0.radius}.max()!))
        for track in tracks {
            history.append([track.samples.map{Double($0.contacts)},track.samples.map{Double($0.rg)}])
        }
        for field in 0...1 {
            let values=history.flatMap{$0[field]}
            let a=values.min()!,b=values.max()!,pad=max(field==0 ? 1:0.001,(b-a)*0.12)
            limits.append((max(0,field==0 ? floor(a-pad):a-pad),field==0 ? ceil(b+pad):b+pad))
        }
        playing=stop>0
    }
    var single:Int? {tracks.count==1 ? 0:solo}
    var angle:Double {yaw+(spin && stop>0 ? Double(frame)*2*Double.pi/600:0)}
    var active:[Int] {single.map{[$0]} ?? Array(tracks.indices)}
    func advance(_ time:Double)->Bool {
        guard playing else {return false}
        let t=min(stop,max(0,Int((time-origin)*25)))
        if t==frame {return false}
        frame=t
        if frame==stop {playing=false;sound?.stop()}
        return true
    }
    func toggle() {
        guard stop>0 else {return}
        if frame==stop && !playing {frame=0}
        origin=ProcessInfo.processInfo.systemUptime-Double(frame)/25
        playing.toggle()
    }
    func seek(_ n:Int) {frame=min(max(n,0),stop);playing=false;sound?.stop()}
    func syncSound(_ muted:Bool) {
        guard let sound else {return}
        sound.stop()
        if playing && !muted {
            sound.currentTime=Double(frame)/25
            sound.play()
        }
    }
    deinit {sound?.stop()}

    func measurements()->Table {
        var columns=["Frame"]
        for i in tracks.indices {
            let t=tracks[i],id="R0\(i+1)"
            if !t.ps.isEmpty {columns.append(id+"_time_ps")}
            if t.sites.trace {columns.append(id+"_contacts")}
            columns.append(id+"_Rg_nm")
        }
        var rows=[[String]]()
        for j in 0...stop {
            var row=[String(tracks[0].numbers[j]+1)]
            for t in tracks {
                if !t.ps.isEmpty {row.append(String(t.ps[j]))}
                if t.sites.trace {row.append(String(t.samples[j].contacts))}
                row.append(String(t.samples[j].rg))
            }
            rows.append(row)
        }
        return Table(names:columns,rows:rows)
    }
}

extension Desk {
    func openMolecules(_ paths:[URL],demo:Bool=false,theme choice:Theme?=nil) throws {
        let pdb=paths.filter{["pdb","ent"].contains($0.pathExtension.lowercased())}
        let runs=paths.filter{["xtc","dcd"].contains($0.pathExtension.lowercased())}
        guard !paths.isEmpty,pdb.count<=1,runs.count<=3,pdb.count+runs.count==paths.count else {
            throw Issue("md [structure.pdb] [run.xtc] [run.dcd] [run.xtc]")
        }
        for u in paths {
            guard (try u.resourceValues(forKeys:[.isRegularFileKey])).isRegularFile==true else {throw Issue("Select a regular file")}
        }
        func read(_ cancelled:()->Bool) throws -> Molecular {
            let sites=try runs.isEmpty ? nil:pdb.first.map{try PDB($0,topologyOnly:true).sites}
            var tracks=[Track]()
            for u in runs.isEmpty ? pdb:runs {
                let t=try Track(u,sites,cancelled:cancelled)
                if let first=tracks.first {
                    guard first.sourceCount==t.sourceCount,first.numbers==t.numbers else {
                        throw Issue("Frame counts differ. Open these runs separately.")
                    }
                    guard first.sites.count==t.sites.count else {throw Issue("Compare trajectories with matching atom counts")}
                }
                tracks.append(t)
            }
            return Molecular(tracks,synthetic:demo)
        }
        loading?.cancel()
        if test {install(try read({false}),choice);return}
        let op=BlockOperation()
        loading=op
        message="Reading molecular data ...    ESC cancels"
        op.addExecutionBlock { [weak self,weak op] in
            guard let op else {return}
            let result=Result {try read({op.isCancelled})}
            DispatchQueue.main.async { [weak self] in
                guard let self,self.loading===op,!op.isCancelled else {return}
                self.loading=nil
                self.attempt {self.install(try result.get(),choice)}
                self.redraw()
            }
        }
        importQueue.addOperation(op)
    }
    func playDemo(_ choice:Theme?) throws {
        let base=Bundle.main.resourceURL!.appendingPathComponent("Examples/Orbit")
        try openMolecules(["Coil.pdb","A.xtc","B.dcd","C.xtc"].map{base.appendingPathComponent($0)},demo:true,theme:choice)
    }
    private func install(_ t:Molecular,_ choice:Theme?) {
        endMD()
        choices=[];plotPage=nil;confirm=nil;editing=false;prompt()
        t.oldEnglish=panel.english;t.oldTheme=theme;t.oldStyle=style
        t.previousScope=(panel.selector,panel.magnification,panel.brightness,panel.held)
        if panel.held {t.previousImage=panel.signalImage}
        theme=choice ?? (theme == .color ? .amber:theme)
        if t.synthetic && !test,let music=Bundle.main.url(forResource:"Relay-03",withExtension:"wav") {
            t.sound=NSSound(contentsOf:music,byReference:false)
        }
        panel.english=false;style = .damaged
        panel.held=false;panel.selector=0;panel.magnification=0
        if panel.brightness==0 {panel.brightness=lastLight}
        film=t;beamKey=""
        t.origin=ProcessInfo.processInfo.systemUptime
        t.syncSound(panel.muted)
    }
    func endMD() {
        guard let t=film else {return}
        panel.english=t.oldEnglish;theme=t.oldTheme;style=t.oldStyle
        (panel.selector,panel.magnification,panel.brightness,panel.held)=t.previousScope
        if let old=t.previousImage {panel.signalImage=old}
        panel.tapeClock=nil;film=nil;beamKey=""
        panel.needsDisplay=true
    }
    func tapeKey(_ key:String)->Bool {
        if loading != nil && key=="esc" {
            loading?.cancel();loading=nil;clearStatus();return true
        }
        guard let t=film,cmd.isEmpty,!editing,choices.isEmpty,confirm==nil else {return false}
        switch key {
        case "esc":endMD()
        case " ","return":t.toggle();t.syncSound(panel.muted)
        case "left","right":t.seek(t.frame+(key=="right" ? 1:-1))
        case "up","down":t.seek(t.frame+(key=="up" ? 10:-10))
        case "home":t.seek(0)
        case "end":t.seek(t.stop)
        case "0","1","2","3":
            let n=Int(key)!
            if n<=t.tracks.count {t.solo=n==0 ? nil:n-1}
        case "[","]":t.yaw+=key=="[" ? -0.14:0.14
        case "/":t.yaw=0;t.pitch=0;t.spin=false
        default:return false
        }
        clearStatus()
        return true
    }
    func tapeBitmap(_ tape:Molecular,_ a:Canvas,clean:Bool=false)->NSBitmapImageRep {
        refreshScope()
        return a.bitmap {
            tape.draw(a)
            if clean {return}
            if !choices.isEmpty {drawMenu(a);return}
            if cmd.isEmpty && marked.isEmpty && message.isEmpty {return}
            a.fill(65,650,895,62,hex(0x1a1c1b))
            if !message.isEmpty {a.text(short(message,62),80,667,failure ? a.red:a.green,26)}
            else {
                let label=">>> "+String(cmd.prefix(caret))+marked+"_"+String(cmd.dropFirst(caret))
                a.text(short(label,60),80,667,a.white,28)
            }
        }
    }
}
