import AppKit

// A snapshot of the phosphor trace. HOLD retains just this compact drawing.
struct Beam {
    var title:String
    var notes:[String]=[]
    var footer="",detail=""
    var lines=[[NSPoint]](),dots=[NSPoint](),bars=[NSRect]()
    var focus:NSPoint?
    var vertical=false
    init(_ title:String){self.title=title}

    mutating func plot(_ xy:[Point],index:Int?,zoom:Int=1,connected:Bool=true,zero:Bool=false) {
        guard !xy.isEmpty else {return}
        let selected=index.flatMap{xy.indices.contains($0) ? xy[$0]:nil}
        var l=Double.infinity,h = -l,b=l,t=h
        for (x,y) in xy where x.isFinite && y.isFinite {
            l=min(l,x);h=max(h,x);b=min(b,y);t=max(t,y)
        }
        if zero {t=max(abs(b),abs(t));b = -t}
        guard (h-l).isFinite,(t-b).isFinite else {return}
        func norm(_ z:Double,_ low:Double,_ high:Double)->Double {high>low ? (z-low)/(high-low):0.5}
        let z=Double(zoom)
        func origin(_ v:Double)->Double {
            if z>1 && !connected && selected != nil {return v-0.5/z}
            return max(0,min(1-1/z,v-0.5/z))
        }
        let ox=origin(selected.map{norm($0.0,l,h)} ?? 0.5)
        let oy=connected ? 0:origin(selected.map{norm($0.1,b,t)} ?? 0.5)
        func pixel(_ p:Point)->NSPoint {
            NSPoint(x:47+250*z*(norm(p.0,l,h)-ox),y:244-144*(connected ? 1:z)*(norm(p.1,b,t)-oy))
        }
        if zero {lines.append([pixel((l,0)),pixel((h,0))])}
        var segment=[NSPoint]()
        // Retain extrema in dense waveforms, in the original acquisition order.
        let step=max(1,xy.count/400)
        for k in stride(from:0,to:xy.count,by:step) {
            let end=min(k+step,xy.count)
            var lo=k,hi=k
            for j in k..<end {
                if xy[j].1<xy[lo].1 {lo=j}
                if xy[j].1>xy[hi].1 {hi=j}
            }
            for j in lo==hi ? [lo]:[min(lo,hi),max(lo,hi)] {
                let p=xy[j]
                if p.0.isFinite && p.1.isFinite {
                    if connected {segment.append(pixel(p))}
                    else {dots.append(pixel(p))}
                } else if !segment.isEmpty {
                    lines.append(segment);segment=[]
                }
            }
        }
        if !segment.isEmpty {lines.append(segment)}
        if let p=selected,p.0.isFinite,p.1.isFinite {focus=pixel(p);vertical=connected}
    }

    mutating func histogram(_ values:[Double],scree:Bool=false) {
        guard let low=values.min(),let high=values.max(),(high-low).isFinite else {return}
        var counts=values
        if !scree {
            let n=high==low ? 1:min(32,max(5,Int(sqrt(Double(values.count))*1.6)))
            counts=Array(repeating:0.0,count:n)
            for v in values {counts[high==low ? 0:min(n-1,Int((v-low)/(high-low)*Double(n)))]+=1}
        }
        let w=246/Double(counts.count),height=144/max(counts.max() ?? 1,1)
        for (i,c) in counts.enumerated() where c>0 {
            let h=max(1.5,c*height)
            bars.append(NSRect(x:49+w*Double(i),y:244-h,width:w*0.78,height:h))
        }
        lines.append([NSPoint(x:47,y:244),NSPoint(x:297,y:244)])
    }

    func image()->NSImage {
        let img=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:688,pixelsHigh:688,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:32)!
        NSGraphicsContext.saveGraphicsState()
        let ctx=NSGraphicsContext(bitmapImageRep:img)!.cgContext
        NSGraphicsContext.current=NSGraphicsContext(cgContext:ctx,flipped:true)
        ctx.translateBy(x:0,y:688);ctx.scaleBy(x:2,y:-2);ctx.clear(CGRect(x:0,y:0,width:344,height:344))
        let a=Canvas(.green),p=hex(0xc3f3d4),hot=hex(0xe0ffe4)
        let glow=NSShadow();glow.shadowOffset = .zero;glow.shadowColor=hex(0x92edb8).withAlphaComponent(0.85)
        glow.shadowBlurRadius=4;glow.set()
        func text(_ s:String,_ y:Double,_ width:Double,_ size:Double=21) {
            let str=short(s,Int(width/8.5))
            a.text(str,172,y,p,min(size,2*width/Double(max(1,cells(str)))),0.5)
        }
        if !footer.isEmpty {text(footer,265,226)}
        if !detail.isEmpty {text(detail,footer.isEmpty ? 265:289,180,18)}
        if title=="NO NUMBERS" {text("—",160,190)}
        for (i,s) in notes.enumerated() {
            let y=160+Double(2*i-notes.count+1)*16
            text(s,y,abs(y-160)>54 ? 222:266,23)
        }
        ctx.clip(to:CGRect(x:39,y:87,width:266,height:170))
        for bar in bars {
            p.withAlphaComponent(0.3).setFill();bar.fill()
            a.rect(bar.minX,bar.minY,bar.width,bar.height,p,1.6)
        }
        for path in lines where !path.isEmpty {
            if path.count==1 {a.fill(path[0].x-2,path[0].y-2,4,4,p);continue}
            let stroke=NSBezierPath();stroke.lineWidth=1.9;stroke.lineJoinStyle = .round
            stroke.move(to:path[0]);for q in path.dropFirst(){stroke.line(to:q)}
            p.setStroke();stroke.stroke()
        }
        for q in dots {a.rect(q.x-3,q.y-3,6,6,p,1.8)}
        if let q=focus {
            a.line(q.x,89,q.x,255,hot,1.25)
            if !vertical {a.line(43,q.y,301,q.y,hot,1.25)}
            a.rect(q.x-6,q.y-6,12,12,hot,2)
        }
        NSGraphicsContext.restoreGraphicsState()
        let scope=NSImage(size:NSSize(width:344,height:344))
        scope.addRepresentation(img)
        return scope
    }
}

let scopeModes=["auto","trace","dist","stat","cursor","file"]

extension Desk {
    func refreshScope(export:Bool=false) {
        if let tape=film {
            panel.grid=tape.grid
            let seconds=tape.frame/25
            panel.tapeClock=String(format:"%02d%02d%02d",seconds/3600,seconds/60%60,seconds%60)
            if panel.held {return}
            let key="T \(theme.rawValue) \(tape.frame) \(tape.playing) \(tape.single ?? -1) \(panel.selector) \(panel.magnification)"
            if key != beamKey {
                panel.signalImage=tape.scope(panel.selector,1<<panel.magnification,theme);beamKey=key
            }
            return
        }
        panel.grid=book?.grid ?? defaultGrid
        if panel.held {return}
        let view:Page=export ? .graph:(page == .help ? back:page)
        let key="\(previewFiles) \(view) \(row) \(col) \(fileIndex) \(inspect ?? -1) \(panel.selector) \(panel.magnification)"
        if key==beamKey {return}
        let beam=auxiliary(view)
        panel.signalImage=beam.image()
        beamKey=key;beamTitle=beam.title
    }
    func auxiliary(_ view:Page)->Beam {
        let mode=scopeModes[panel.selector],zoom=1<<panel.magnification
        func idle(_ s:String)->Beam {
            var f=Beam(s)
            f.lines=[(0...112).map{i in NSPoint(x:24+Double(i)*2.65,y:172+0.46*sin(Double(i)*83))}]
            return f
        }
        func file(_ name:String,_ path:String,_ size:Int?,_ table:Table?)->Beam {
            var f=Beam("FILE")
            f.notes=[short(name,23),cells(path)>27 ? ".."+String(path.suffix(20)):path]
            if let t=table {f.notes.append("\(t.rows.count) ROW  \(t.names.count) COL")}
            if let n=size {f.footer=ByteCountFormatter.string(fromByteCount:Int64(n),countStyle:.file)}
            return f
        }
        func distribution(_ table:Table,_ field:Int,_ density:Bool)->Beam {
            let v=table.vector(field),s=Summary(v)
            guard let lo=v.min(),let hi=v.max() else {return idle("NO NUMBERS")}
            var f=Beam(density ? "DIST":"STAT")
            if density {f.histogram(v);f.footer=fmt(lo)+" ... "+fmt(hi)}
            else {
                f.notes=["N     \(s.n)","MEAN  "+fmt(s.mean,6),"SD    "+fmt(s.sd,6),"MIN   "+fmt(lo,6),"MAX   "+fmt(hi,6)]
            }
            f.detail=short(table.names[field],19);return f
        }
        if view == .files {
            if !previewFiles && mode=="auto" && book==nil {return idle("")}
            guard entries.indices.contains(fileIndex) else {return idle("STANDBY")}
            let e=entries[fileIndex]
            var preview:Table?
            if !e.dir,e.size<=512*1024,["csv","tsv"].contains(e.url.pathExtension.lowercased()) {
                preview=try? Table.read(e.url)
            }
            if mode=="file" {return file(e.label,current,e.dir ? nil:e.size,preview)}
            var f=idle("");
            if let t=preview,let j=t.numeric.last {
                if mode=="stat" || mode=="dist" {return distribution(t,j,mode=="dist")}
                f=wave(t,j,mode=="cursor" ? 0:nil,zoom);f.title="PREVIEW";f.footer="\(t.rows.count) × \(t.names.count)"
            }
            return f
        }
        guard let b=book else {return idle("STANDBY")}
        let t=b.table
        if mode=="file" {return file(b.name,sourceFolder,sourceSize,t)}
        let g=view == .graph ? graph:nil
        let index=inspect ?? 0
        var j=col
        if let kind=b.chart,g != nil {
            if [.violin,.mean,.box].contains(kind) {j=b.selected[min(index,b.selected.count-1)]}
            else if kind == .strip,let g,g.points.indices.contains(index) {j=b.selected[Int(g.points[index].0.rounded())-1]}
            else if kind == .km || kind == .forest {j=b.selected.first ?? col}
            else {j=b.selected.last ?? col}
        }
        j=max(0,min(t.names.count-1,j))
        if mode=="trace" {return wave(t,j,view == .sheet ? row:nil,zoom)}
        if mode=="dist" || mode=="stat" || (mode=="auto" && (view == .report || (view == .graph && b.chart == .hist))) {
            return distribution(t,j,mode=="dist")
        }
        guard let g,let kind=b.chart else {
            if mode=="cursor" {
                var f=Beam("CELL")
                f.notes=[t.id(j)+"\(row+1)",t.rows[row][j]];f.footer=t.names[j];return f
            }
            return wave(t,j,row,zoom)
        }
        if kind == .heatmap {
            let r=min(index,g.heat.count-1)
            var f=Beam("PROFILE")
            f.plot(g.heat[r].enumerated().map{(Double($0.offset),$0.element ?? .nan)},index:nil,zoom:zoom)
            f.footer=t.firstIsID ? t.rows[r][0]:"ROW \(r+1)"
            
            return f
        }
        if kind == .corr || kind == .forest || kind == .km {
            var f=Beam(kind == .corr ? "PEARSON":kind == .forest ? "INTERVAL":"AT RISK")
            let s=g.readings[index]
            f.notes=s.components(separatedBy:"  ").map{$0.trimmingCharacters(in:.whitespaces)}.filter{!$0.isEmpty}
            
            return f
        }
        if mode=="auto",kind == .pca {
            var f=Beam("SCREE / %")
            f.histogram(Array(g.variance.prefix(16)),scree:true)
            f.footer="PC1+2   "+fmt(g.variance[0]+g.variance[1],4)+"%"
            return f
        }
        if mode=="auto",g.fit != nil || g.logistic != nil {
            let pts=g.points.map{p -> Point in
                let fit=g.logistic?.value(p.0) ?? (g.fit!.intercept+g.fit!.slope*p.0)
                return (fit,p.1-fit)
            }
            var f=Beam("RESIDUAL")
            f.plot(pts,index:inspect,zoom:zoom,connected:false,zero:true)
            f.footer=inspect==nil ? "Δy":"Δy  "+fmt(pts[index].1,6)
            return f
        }
        if [.violin,.box,.mean,.strip].contains(kind) {
            var f=Beam("OBSERVED")
            let v=t.vector(j)
            f.plot(v.enumerated().map{(Double($0.offset),$0.element)},index:nil,zoom:zoom,connected:false)
            f.footer=short(t.names[j],11)+"   n=\(v.count)"
            return f
        }
        if kind == .paired {
            let trace=g.traces[index/b.selected.count]
            var f=Beam("PAIRED");f.plot(trace.path,index:index%b.selected.count,zoom:zoom)
            f.footer=trace.name;return f
        }
        guard !g.points.isEmpty else {return idle("STANDBY")}
        let line=kind == .line || kind == .density || kind == .ecdf
        var f=Beam(kind == .volcano ? "VOLCANO":line ? "TRACE":"CURSOR")
        let p=g.points[index]
        if (kind == .ecdf || kind == .density),let tr=g.traces.first(where:{$0.name==g.tags[index]}) {
            f.plot(tr.path,index:tr.path.firstIndex(where:{$0==p}),zoom:zoom)
        } else {
            f.plot(g.points,index:inspect ?? (mode=="cursor" || zoom>1 || kind == .volcano ? 0:nil),zoom:zoom,connected:line)
        }
        f.footer="X "+fmt(p.0,5)+"   Y "+fmt(p.1,5)
        if kind == .ecdf || kind == .density {
            f.detail=short(g.tags[index],17)
            return f
        }
        if inspect==nil && mode=="auto" && zoom==1 && kind != .volcano {
            return f
        }
        f.detail=kind == .volcano ? short(g.tags.indices.contains(index) ? g.tags[index]:"#\(index+1)",18):""
        return f
    }
    func wave(_ t:Table,_ j:Int,_ cursor:Int?,_ zoom:Int)->Beam {
        var f=Beam(short(t.names[j],18))
        let n=t.rows.count,m=min(n,max(3,n/zoom)),k=max(0,min(n-m,(cursor ?? n/2)-m/2))
        let pts=(k..<(k+m)).map{(Double($0),val(t.rows[$0][j]) ?? Double.nan)}
        f.plot(pts,index:cursor.map{$0-k})
        if let r=cursor {
            f.footer=t.id(j)+"\(r+1)  "+short(t.rows[r][j],14)
        }
        if f.lines.isEmpty {f.notes=["—"]}
        return f
    }
}


extension Desk {
    func scopeCommand(_ option:String,_ arg:String="") throws {
        let p=panel
        if let i=scopeModes.firstIndex(of:option) {
            guard !p.held else {throw Issue("HOLD active. Cmd+K releases it.")}
            p.selector=i
        } else {
            switch option {
            case "next","prev":
                guard !p.held else {throw Issue("HOLD active. Cmd+K releases it.")}
                p.selector=(p.selector+(option=="next" ? 1:5))%6
            case "zoom","in","out":
                guard !p.held else {throw Issue("HOLD active. Cmd+K releases it.")}
                if option=="zoom" {
                    guard let z=["1","2","4","8"].firstIndex(of:arg) else {throw Issue("scope zoom 1 / 2 / 4 / 8")}
                    p.magnification=z
                } else {p.magnification=max(0,min(3,p.magnification+(option=="in" ? 1:-1)))}
            case "hold","live":
                refreshScope()
                p.held=option=="hold" && !p.held
            case "off","on","power","brighter","dimmer","light":
                if p.brightness>0 {lastLight=p.brightness}
                switch option {
                case "light":
                    guard let n=Int(arg),(0...4).contains(n) else {throw Issue("scope light 0..4")}
                    p.brightness=n
                case "brighter":p.brightness=min(4,p.brightness+1)
                case "dimmer":p.brightness=max(0,p.brightness-1)
                default:p.brightness=option=="off" || (option=="power" && p.brightness>0) ? 0:lastLight
                }
            default:throw Issue("scope auto / trace / dist / stat / cursor / file / off")
            }
        }
        refreshScope()
        p.click()
    }
}
