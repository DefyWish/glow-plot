import AppKit

extension Graph {
    private func ink(_ a:Canvas,_ i:Int)->NSColor { [a.green,a.red,a.gold,a.white][i%4] }
    private func traceLine(_ path:NSBezierPath,_ a:Canvas,_ i:Int,_ width:Double) {
        let patterns:[[CGFloat]]=[[],[14,6],[4,5],[16,4,3,4]]
        let dash=patterns[i%4]
        if !dash.isEmpty {path.setLineDash(dash,count:dash.count,phase:0)}
        path.lineWidth=width;ink(a,i).setStroke();path.stroke()
    }
    func drawKey(_ a:Canvas) {
        let step=min(220.0,650/Double(traces.count))
        let x=932-Double(traces.count)*step
        for (j,trace) in traces.enumerated() {
            let u=x+Double(j)*step
            let path=NSBezierPath()
            path.move(to:NSPoint(x:u,y:141));path.line(to:NSPoint(x:u+47,y:141))
            traceLine(path,a,j,3)
            a.text(short(trace.name,Int((step-63)/10.5)),u+55,130,ink(a,j),21)
        }
    }
    func drawStatistics(_ a:Canvas,kind:Kind,x:(Double)->Double,y:(Double)->Double,
                        left:Double,right:Double,top:Double,bottom:Double) {
        func square(_ u:Double,_ v:Double,_ r:Double,_ color:NSColor) {
            a.fill(u-r,v-r,2*r,2*r,a.bg);a.rect(u-r,v-r,2*r,2*r,color,2)
        }
        switch kind {
        case .violin,.mean,.strip:
            let half=min(86,(right-left)/Double(labels.count)*0.356)
            for (j,interval) in intervals.enumerated() {
                let u=x(Double(j+1)),col=ink(a,j)
                switch kind {
                case .violin:
                    let path=NSBezierPath()
                    let curve=traces[j].path
                    path.move(to:NSPoint(x:u,y:y(curve[0].0)))
                    for (z,f) in curve {path.line(to:NSPoint(x:u+half*f,y:y(z)))}
                    for (z,f) in curve.reversed() {path.line(to:NSPoint(x:u-half*f,y:y(z)))}
                    path.close();col.withAlphaComponent(0.22).setFill();path.fill()
                    col.setStroke();path.lineWidth=2.6;path.stroke()
                    a.line(u,y(interval.0),u,y(interval.1),a.white,5)
                    let med=y(points[j].1)
                    a.line(u-17,med,u+17,med,a.white,2)
                    square(u,med,6,a.white)
                case .mean:
                    let lo=y(interval.0),hi=y(interval.1),r=min(24,half*0.52)
                    a.line(u,lo,u,hi,col,3)
                    for v in [lo,hi] {a.line(u-r,v,u+r,v,col,3)}
                    square(u,y(points[j].1),9,col)
                    a.fill(u-4,y(points[j].1)-4,8,8,col)
                    let label=fmt(points[j].1,4)
                    let above=hi>top+30
                    a.text(label,u,above ? hi-29:lo+6,a.white,min(22,2*half/Double(label.count)),0.5)
                default:
                    let v=y(interval.0)
                    a.line(u-half,v,u+half,v,col,3)
                    a.line(u-half,v-4,u-half,v+4,col,2)
                    a.line(u+half,v-4,u+half,v+4,col,2)
                }
            }
            if kind == .strip {
                for p in points {
                    let u=x(p.0),v=y(p.1),c=ink(a,Int(p.0.rounded())-1)
                    if points.count>500 {a.fill(u-1.6,v-1.6,3.2,3.2,c.withAlphaComponent(0.65))}
                    else {square(u,v,points.count>120 ? 3.0:4.5,c)}
                }
            }
        case .paired:
            for tr in traces {
                let path=NSBezierPath()
                for (j,p) in tr.path.enumerated() {
                    let s=NSPoint(x:x(p.0),y:y(p.1))
                    if j==0 {path.move(to:s)} else {path.line(to:s)}
                }
                let up=tr.path.last!.1>=tr.path.first!.1
                if !up {path.setLineDash([7,4],count:2,phase:0)}
                (up ? a.green:a.red).withAlphaComponent(traces.count<25 ? 0.76:0.34).setStroke()
                path.lineWidth=1.8;path.stroke()
            }
            for p in points { square(x(p.0),y(p.1),points.count<100 ? 5:3,a.white) }
        case .ecdf,.km,.density:
            for (j,tr) in traces.enumerated() {
                let path=NSBezierPath()
                let first=tr.path.first!
                path.move(to:NSPoint(x:kind == .ecdf ? left:x(first.0),y:y(first.1)))
                for p in tr.path {path.line(to:NSPoint(x:x(p.0),y:y(p.1)))}
                if kind == .ecdf {path.line(to:NSPoint(x:right,y:y(1)))}
                traceLine(path,a,j,2.8)
                for mark in tr.marks {
                    let u=x(mark.0),v=y(mark.1)
                    a.line(u-5,v,u+5,v,ink(a,j),2)
                    a.line(u,v-7,u,v+7,ink(a,j),2)
                }
            }
        case .residual,.bland:
            for (j,z) in references.enumerated() {a.line(left,y(z),right,y(z),j==0 ? a.gold:a.red,j==0 ? 2.4:2,j>0)}
        case .qq:
            let l=references[0]*xs.lo+references[1],r=references[0]*xs.hi+references[1]
            a.line(left,y(l),right,y(r),a.red,2.4)
        default:break
        }
    }

    func drawMatrix(_ a:Canvas,top:Double,bottom:Double,grid:Bool,inspect:Int?) {
        let n=labels.count,dx=700/Double(n),dy=(bottom-top)/Double(n),left=216.0
        let gap:Double=grid ? 2:0
        let selection=inspect.flatMap{points.indices.contains($0) ? points[$0]:nil}
        let size=min(23,dy*0.76,dx/2.92)
        for j in 0..<n {
            let x=left+dx*Double(j),y=top+dy*Double(j)
            a.text(short(labels[j],min(12,Int(243/size))),left-13,y+(dy-size)/2,a.gold,size,1)
            a.text(short(labels[j],Int((dx-4)*2/size)),x+dx/2,top-size-9,a.gold,size,0.5)
            for i in 0..<n {
                let x=left+dx*Double(i),v=heat[j][i]!
                let color=v<0 ? a.green:a.red
                let level=a.theme == .color ? abs(v)*0.84:(v+1)*0.43
                let tone=a.bg.blended(withFraction:level,of:color)!
                a.fill(x,y,dx-gap,dy-gap,tone)
                let label=String(format:"%+.2f",v)
                a.text(label,x+dx/2,(y+(dy-size)/2)-1,level>0.43 ? NSColor.black:a.white,size,0.5)
                if let p=selection,Int(p.0)==i && Int(p.1)==j {
                    a.rect(x+2,y+2,dx-gap-4,dy-gap-4,a.white,3)
                }
            }
        }
        a.text("-1",left,bottom+19,a.green,23)
        a.text("+1",left+700,bottom+19,a.red,23,1)
        for j in 0..<200 {
            let t=Double(j)/100-1
            let f=a.theme == .color ? abs(t)*0.84:(t+1)*0.43
            a.fill(left+46+3.04*Double(j),bottom+26,3.2,11,a.bg.blended(withFraction:f,of:t<0 ? a.green:a.red)!)
        }
    }

    func drawForest(_ a:Canvas,top:Double,bottom:Double,grid:Bool,inspect:Int?) {
        let left=244.0,right=868.0,step=(bottom-top)/Double(labels.count)
        func x(_ v:Double)->Double {left+(right-left)*xs.fraction(v)}
        a.text("Reference = "+fmt(references[0]),left,128,a.gold,22)
        for z in xs.ticks {
            let u=x(z),label=fmt(z,4)
            if grid {a.line(u,top,u,bottom,a.lineColor,1.5,true)}
            a.line(u,bottom,u,bottom+7,a.white)
            a.text(label,u,bottom+11,a.gold,min(22,140/Double(label.count)),0.5)
        }
        a.line(left,bottom,right,bottom,a.white,2)
        let ref=x(references[0])
        if ref>=left && ref<=right {a.line(ref,top,ref,bottom,a.red,2.5)}
        a.text(short(xlabel,48),(left+right)/2,bottom+49,a.gold,24,0.5)
        for i in labels.indices {
            let v=top+step*(Double(i)+0.5),lo=x(intervals[i].0),hi=x(intervals[i].1),u=x(points[i].0)
            let selected=inspect==i,col=selected ? a.gold:a.green
            if selected {a.fill(75,v-step/2,875,step,col.withAlphaComponent(0.15))}
            let size=min(22,step*0.74)
            a.text(short(labels[i],Int(300/size)),left-17,v-size/2,selected ? a.gold:a.white,size,1)
            if hi>=left && lo<=right {
                a.line(max(lo,left),v,min(right,hi),v,col,2.6)
                for h in [lo,hi] where h>=left && h<=right {a.line(h,v-6,h,v+6,col,2)}
                if u>=left && u<=right {a.fill(u-6,v-6,12,12,col)}
            }
        }
    }
}
