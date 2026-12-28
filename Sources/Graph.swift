import AppKit
typealias Point = (Double,Double)
struct Scale {
    var lo,hi:Double
    var ticks:[Double]
    init(_ minValue:Double,_ maxValue:Double,_ fixed:[Double]?=nil) throws {
        var a=fixed?.first ?? minValue, b=fixed?.last ?? maxValue
        if a==b {let pad=max(1,abs(a)*0.05);a-=pad;b+=pad}
        let unit=pow(10,floor(log10((b-a)/6)))
        guard unit.isNormal, (b-a).isFinite, abs(a/unit)<1e14 else {throw Issue("Axis range too small or large")}
        let step=([1.0,1.5,2,2.5,5,10,12.5,15,20].first{(b-a)/(unit*$0)<=7.01} ?? 10)*unit
        let start=floor(a/step+1e-10)*step, end=ceil(b/step-1e-10)*step
        lo=fixed == nil ? start:a;hi=fixed == nil ? end:b
        guard hi>lo,hi.isFinite,lo.isFinite else {throw Issue("Adjust scale")}
        var marks=[Double]()
        for i in 0...9 {
            let t=start+Double(i)*step
            if t>=lo-1e-8*step && t<=hi+1e-8*step {marks.append(abs(t)<step*1e-10 ? 0 : t)}
        }
        ticks=marks
    }
    func fraction(_ x:Double)->Double {max(-4,min(5,(x-lo)/(hi-lo)))}
}

struct Graph {
    var points=[Point](),tags=[String](),labels=[String](),boxes=[[Double]](),heat=[[Double?]]()
    var traces=[Trace](),intervals=[Point](),references=[Double](),readings=[String]()
    var variance=[Double]()
    var xs:Scale,ys:Scale
    var width=0.0,fit:Regression?,logistic:Logistic?,skipped=0
    var xlabel="",ylabel="",mode:String
    init(_ b:Book) throws {
        guard let kind=b.chart else {throw Issue("Choose a plot")}
        let c=b.selected,t=b.table
        guard let i=c.first else {throw Issue("SPACE selects columns")}
        mode=kind.rawValue.uppercased()
        var xlo=0.0,xhi=1.0,ylo=0.0,yhi=1.0
        if !Kind.pages[0].contains(kind) {
            xs=try Scale(0,1);ys=xs
            try prepareStatistics(kind,b)
            if !b.xlabel.isEmpty {xlabel=b.xlabel}
            if !b.ylabel.isEmpty {ylabel=b.ylabel}
            return
        }
        switch kind {
        case .hist:
            let v=t.vector(i)
            guard let l=v.min(),let h=v.max(),l<h,(h-l).isNormal else {throw Issue("Need varying numeric values")}
            let n=b.bins ?? min(48,max(3,Int(sqrt(Double(v.count)).rounded(.up))))
            width=(h-l)/Double(n)
            guard width.isNormal else { throw Issue("Rescale values") }
            var counts=[Double](repeating:0,count:n)
            for a in v {counts[min(n-1,Int((a-l)/width))]+=1}
            let binWidth=width;points=counts.indices.map{(l+(Double($0)+0.5)*binWidth,counts[$0])}
            xlo=l;xhi=h;yhi=counts.max()!
            xlabel=t.names[i];ylabel="Count";skipped=t.rows.count-v.count
        case .box:
            guard c.count<=20 else {throw Issue("Select up to 20 columns")}
            for j in c {
                let a=t.vector(j).sorted()
                guard !a.isEmpty else {throw Issue("No numbers in "+t.names[j])}
                let l=quantile(a,0.25),h=quantile(a,0.75),d=1.5*(h-l)
                let low=a.first{$0>=l-d}!,high=a.last{$0<=h+d}!
                boxes.append([low,l,quantile(a,0.5),h,high])
                labels.append(t.names[j]);skipped+=t.rows.count-a.count
                for z in a where z<low || z>high {points.append((Double(labels.count),z))}
                ylo=labels.count==1 ? a.first! : min(ylo,a.first!)
                yhi=labels.count==1 ? a.last! : max(yhi,a.last!)
            }
            xlo=0.5;xhi=Double(labels.count)+0.5;ylabel="Value";xlabel="Group"
        case .heatmap:
            guard c.count<=64,t.rows.count<=240 else {throw Issue("Heatmap limit 240 rows / 64 columns")}
            heat=t.rows.map{r in c.map{ val(r[$0]) }}
            let v=heat.flatMap{$0.compactMap{$0}}
            guard !v.isEmpty else {throw Issue("No numeric values")}
            ylo=v.min()!;yhi=v.max()!;skipped=t.rows.count*c.count-v.count
            labels=c.map{t.names[$0]}
        case .scatter,.line,.volcano,.bar,.pca:
            if kind == .pca {
                let (xy,e)=try pca(t,c);points=xy;variance=e
                xlabel="PC1  "+fmt(e[0],4)+"%";ylabel="PC2  "+fmt(e[1],4)+"%"
                mode="PCA / CENTERED"
            } else if kind == .bar {
                guard c.count<=2 else {throw Issue("Bar: select values or labels + values")}
                let j=c.last!
                for (r,row) in t.rows.enumerated() {
                    if let z=val(row[j]) {
                        labels.append(c.count==2 ? row[i] : (t.id(0)=="ID" ? row[0] : String(r+1)))
                        points.append((Double(labels.count),z))
                    }
                }
                guard labels.count<=100 else {throw Issue("Bar limit 100 rows")}
                xlabel=c.count==2 ? t.names[i] : "Sample";ylabel=t.names[j];width=0.68
            } else {
                guard c.count==2 else {throw Issue("Select X and Y with SPACE")}
                points=t.pairs(i,c[1]);xlabel=t.names[i];ylabel=t.names[c[1]]
                if kind == .volcano {
                    guard points.allSatisfy({$0.1>0 && $0.1<=1}) else {throw Issue("Volcano: Y must be in (0, 1]")}
                    points=points.map{($0.0,-log10($0.1))}
                    ylabel="-log10("+ylabel+")"
                }
                if b.fit && (kind == .scatter || kind == .line) {
                    if b.fourPL {logistic=try Logistic(points);mode="4PL FIT"}
                    else {fit=try Regression(points);mode="LINEAR FIT"}
                }
            }
            guard !points.isEmpty else {throw Issue("No complete numeric observations")}
            if t.firstIsID && kind != .bar {
                tags=t.rows.compactMap { r in c.allSatisfy{val(r[$0]) != nil} ? r[0] : nil }
            }
            skipped=t.rows.count-points.count
            let x=points.map{$0.0},y=points.map{$0.1}
            xlo=x.min()!;xhi=x.max()!;ylo=y.min()!;yhi=y.max()!
            if kind == .bar {xlo=0.5;xhi=Double(labels.count)+0.5;ylo=min(0,ylo);yhi=max(0,yhi)}
            if kind == .volcano {xhi=max(2,abs(xlo),abs(xhi));xlo = -xhi;ylo=0;yhi=max(1.5,yhi)}
            if let f=fit {
                let ends=[xlo*f.slope+f.intercept,xhi*f.slope+f.intercept]
                ylo=min(ylo,ends.min()!);yhi=max(yhi,ends.max()!)
            }
        default:throw Issue("Unknown chart")
        }
        let cat=kind == .bar || kind == .box
        xs=try Scale(xlo,xhi,cat ? [xlo,xhi] : b.xrange)
        ys=try Scale(ylo,yhi,b.yrange)
        if !b.xlabel.isEmpty {xlabel=b.xlabel}
        if !b.ylabel.isEmpty {ylabel=b.ylabel}
    }
    func draw(_ a:Canvas,_ b:Book,full:Bool,inspect:Int?=nil) {
        guard let kind=b.chart else {return}
        var info=[Kind.mean,.corr,.paired].contains(kind) ? mode:""
        if skipped>0 {info += "  -\(skipped)"}
        let plain=b.title.isEmpty && info.isEmpty
        NSGraphicsContext.saveGraphicsState()
        defer {NSGraphicsContext.restoreGraphicsState()}
        if plain {NSGraphicsContext.current?.cgContext.translateBy(x:0,y:-47)}
        else {a.header(b.title,info)}
        let left=156.0,right=921.0,top=174.0,bottom=(full ? 597.0 : 501.0)+(plain ? 47:0)
        let w=right-left,h=bottom-top
        func x(_ z:Double)->Double {left+w*xs.fraction(z)}
        func y(_ z:Double)->Double {bottom-h*ys.fraction(z)}
        if kind == .corr {
            drawMatrix(a,top:top,bottom:bottom,grid:b.grid,inspect:inspect);return
        }
        if kind == .forest {
            drawForest(a,top:top,bottom:bottom,grid:b.grid,inspect:inspect);return
        }
        if kind == .heatmap {
            let dx=w/Double(labels.count),dy=h/Double(heat.count)
            let ramp=a.theme == .color ? [a.green,a.bg,a.red] : [a.bg,a.white]
            for (i,row) in heat.enumerated() {
                for (j,v) in row.enumerated() {
                    let t=min(1,max(0,ys.fraction(v ?? 0)))*Double(ramp.count-1)
                    let k=min(Int(t),ramp.count-2)
                    let color=ramp[k].blended(withFraction:t-Double(k),of:ramp[k+1])!
                    a.fill(left+Double(j)*dx,top+Double(i)*dy,dx-(b.grid ? 1:0),dy-(b.grid ? 1:0),v == nil ? hex(0x151515):color)
                }
                if i % max(1,Int(ceil(19/dy)))==0 {
                    let tag=b.table.id(0)=="ID" ? b.table.rows[i][0] : String(i+1)
                    a.text(short(tag,8),left-9,top+dy*(Double(i)+0.5)-9,a.dim,18,1)
                }
            }
            if let i=inspect,heat.indices.contains(i) {
                a.rect(left-2,top+Double(i)*dy-1,w+4,dy+2,a.white,2.5)
            }
            for j in labels.indices where j % max(1,Int(ceil(46/dx)))==0 {
                a.text(short(labels[j],max(4,Int(dx/10))),left+dx*(Double(j)+0.5),bottom+10,a.gold,20,0.5)
            }
            a.text("MIN "+fmt(ys.lo),left,132,ramp.first == a.bg ? a.dim : a.green,23)
            a.text("MAX "+fmt(ys.hi),right,132,a.red,23,1)
            for j in 0..<200 {
                let t=Double(j)/200*Double(ramp.count-1),k=Int(t)
                a.fill(390+Double(j)*1.5,139,1.6,12,ramp[k].blended(withFraction:t-Double(k),of:ramp[k+1])!)
            }
            return
        }
        let multi=[Kind.ecdf,.density,.km].contains(kind)
        a.text(short(ylabel,multi ? 14 : kind == .bland ? 20:48),78,128,a.green,24)
        if multi {drawKey(a)}
        if kind == .bland {
            let s="Bias "+fmt(references[0],4)+"   LoA ["+fmt(references[1],4)+", "+fmt(references[2],4)+"]"
            a.text(s,right,129,a.gold,min(23,1060/Double(s.count)),1)
        }
        a.text(short(xlabel,55),(left+right)/2,bottom+49,a.gold,25,0.5)
        let grid=a.lineColor.withAlphaComponent(0.76)
        for v in ys.ticks {
            let p=y(v)
            if b.grid {a.line(left,p,right,p,grid,1.3,true)}
            a.line(left-8,p,left,p,a.white,2)
            let label=fmt(v,4)
            a.text(label,left-16,p-12,a.green,min(24,158/Double(label.count)),1)
        }
        if labels.isEmpty {
            for v in xs.ticks {
                let p=x(v)
                if b.grid {a.line(p,top,p,bottom,grid,1.3,true)}
                a.line(p,bottom,p,bottom+8,a.white,2)
                let label=fmt(v,4)
                a.text(label,p,bottom+13,a.gold,min(24,165/Double(label.count)),0.5)
            }
        } else {
            let step=max(1,Int(ceil(Double(labels.count)/10)))
            let chars=min(12,Int(w*Double(step)/Double(labels.count)/10))
            for j in labels.indices where j%step==0 {
                a.text(short(labels[j],chars),x(Double(j+1)),bottom+12,a.gold,20,0.5)
            }
        }
        a.line(left,top,left,bottom,a.white,2)
        a.line(left,bottom,right,bottom,a.white,2)
        NSGraphicsContext.saveGraphicsState()
        let pad:Double=kind == .km || kind == .ecdf ? 2:1
        NSRect(x:left-1,y:top-pad,width:w+2,height:h+pad*2).clip()
        if !Kind.pages[0].contains(kind) {
            drawStatistics(a,kind:kind,x:x,y:y,left:left,right:right,top:top,bottom:bottom)
        }
        if kind == .volcano {
            for z in [-1.0,1.0] {a.line(x(z),top,x(z),bottom,a.gold,1.7,true)}
            a.line(left,y(-log10(0.05)),right,y(-log10(0.05)),a.gold,1.7,true)
        }
        if kind == .pca {
            a.line(x(0),top,x(0),bottom,a.white);a.line(left,y(0),right,y(0),a.white)
        }
        if kind == .line && fit==nil && logistic==nil {
            let path=NSBezierPath();path.lineWidth=2
            for (j,p) in points.enumerated() {
                let xy=NSPoint(x:x(p.0),y:y(p.1))
                if j==0 {path.move(to:xy)} else {path.line(to:xy)}
            }
            a.green.setStroke();path.stroke()
        }
        if let f=logistic {
            let path=NSBezierPath();path.lineWidth=3
            let begin=max(0,xs.lo)
            if xs.hi>begin {
                path.move(to:NSPoint(x:x(begin),y:y(f.value(begin))))
                for j in 1...768 {
                    let z=begin+(xs.hi-begin)*(Double(j)/768)
                    path.line(to:NSPoint(x:x(z),y:y(f.value(z))))
                }
                a.red.setStroke();path.stroke()
            }
        }
        if let f=fit {
            a.line(left,y(xs.lo*f.slope+f.intercept),right,y(xs.hi*f.slope+f.intercept),a.red,3)
        }
        if kind == .box {
            for (j,q) in boxes.enumerated() {
                let u=x(Double(j+1)),r=min(55,w/Double(boxes.count)*0.27)
                a.line(u,y(q[0]),u,y(q[4]),a.white)
                for j in [0,4] {a.line(u-r/2,y(q[j]),u+r/2,y(q[j]),a.white,2)}
                a.fill(u-r,y(q[3]),2*r,y(q[1])-y(q[3]),a.bg)
                a.rect(u-r,y(q[3]),2*r,y(q[1])-y(q[3]),a.green,2)
                a.line(u-r,y(q[2]),u+r,y(q[2]),a.gold,4)
            }
        }
        if kind == .hist || kind == .bar {
            for p in points {
                let l=x(p.0-width/2),r=x(p.0+width/2),v=y(p.1),o=y(0)
                let col=p.1<0 ? a.red:a.green
                a.fill(l,min(o,v),r-l-1,abs(o-v),col.withAlphaComponent(0.52))
                a.rect(l,min(o,v),r-l-1,abs(o-v),col,1.6)
            }
            a.line(left,y(0),right,y(0),a.white)
        }
        NSGraphicsContext.restoreGraphicsState()
        if [.line,.scatter,.box,.pca,.volcano,.qq,.residual,.bland].contains(kind) && !(kind == .line && points.count>80) {
            let r:Double=points.count<32 ? 7 : points.count<120 ? 4:2.6
            for p in points {
                let u=x(p.0),v=y(p.1)
                if u<left-0.01 || u>right+0.01 || v<top-0.01 || v>bottom+0.01 {continue}
                if kind == .volcano {
                    if p.1 >= -log10(0.05) && abs(p.0)>=1 {
                        if p.0<0 {a.line(u-4,v,u+4,v,a.green,2);a.line(u,v-4,u,v+4,a.green,2)}
                        else {a.rect(u-3,v-3,6,6,a.red,2)}
                    } else {a.fill(u-1.6,v-1.6,3.2,3.2,a.dim)}
                } else if points.count>300 {a.fill(u-2,v-2,4,4,a.green)}
                else {
                    a.fill(u-r,v-r,2*r,2*r,a.bg)
                    a.rect(u-r,v-r,2*r,2*r,a.green,r>5 ? 3:2)
                }
            }
        }
        if kind == .box,let i=inspect,boxes.indices.contains(i) {
            let u=x(Double(i+1))
            a.line(u,top,u,bottom,a.gold,2,true)
            a.rect(u-8,y(boxes[i][2])-8,16,16,a.white,2)
        } else if let index=inspect,points.indices.contains(index) {
            let p=points[index],u=x(p.0),v=y(p.1)
            if (left...right).contains(u) && (top...bottom).contains(v) {
                a.line(u,top,u,bottom,a.gold,2,true)
                a.line(left,v,right,v,a.gold,2,true)
                a.rect(u-11,v-11,22,22,a.white,2)
            }
        }
        if let f=logistic {
            let at=f.high>f.low ? left+16:right-16
            let anchor:Double=f.high>f.low ? 0:1
            a.text("X50 = "+fmt(f.mid,5)+"   Hill = "+fmt(f.hill,4),at,top+8,a.white,22,anchor)
            a.text("R² = "+fmt(f.r2,5)+"   n = \(points.count)",at,top+36,a.red,22,anchor)
        }
        if let f=fit {
            let side=f.slope>=0 ? left+22:right-22
            let anchor:Double=f.slope>=0 ? 0:1
            let eq="y = "+fmt(f.slope,5)+"x "+(f.intercept<0 ? "- ":"+ ")+fmt(abs(f.intercept),5)
            a.text(eq,side,top+10,a.white,24,anchor)
            a.text("R² = "+fmt(f.r2,5)+"   n = \(points.count)",side,top+43,a.red,23,anchor)
        }
    }
}
