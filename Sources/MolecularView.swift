import AppKit
private func path(_ points:[CGPoint],_ color:NSColor,_ width:Double) {
    guard let first=points.first else {return}
    let c=NSGraphicsContext.current!.cgContext
    c.beginPath();c.move(to:first)
    for p in points.dropFirst(){c.addLine(to:p)}
    c.setLineWidth(width);c.setStrokeColor(color.cgColor)
    c.strokePath()
}
private func disc(_ x:Double,_ y:Double,_ r:Double,_ color:NSColor) {
    color.setFill();NSBezierPath(ovalIn:NSRect(x:x-r,y:y-r,width:r*2,height:r*2)).fill()
}
private func circle(_ x:Double,_ y:Double,_ r:Double,_ color:NSColor,_ width:Double) {
    let p=NSBezierPath(ovalIn:NSRect(x:x-r,y:y-r,width:r*2,height:r*2))
    color.setStroke();p.lineWidth=width;p.stroke()
}

private struct Phosphor {
    let bg,grid,rule,dim,ink:NSColor
    init(_ a:Canvas) {
        let base=hex(0x1a1c1b)
        let bright=a.white
        func tint(_ q:Double)->NSColor {base.blended(withFraction:q,of:bright)!}
        bg=base;ink=bright
        grid=tint(0.128);rule=tint(0.38);dim=tint(0.81)
    }
}

extension Molecular {
    func draw(_ a:Canvas) {
        let p=Phosphor(a)
        a.fill(0,0,1024,768,p.bg)
        let c=NSGraphicsContext.current!.cgContext
        c.setLineCap(.round);c.setLineJoin(.round)
        if let run=single {
            view(a,p,run,74,63,876,stop==0 ? 620:425)
            if stop>0 {
                if tracks[run].sites.trace {
                    trace(a,p,run,0,79,510,412,100,true)
                    trace(a,p,run,1,534,510,412,100,true)
                } else {trace(a,p,run,1,79,510,865,100,true)}
            }
        } else {
            let width=912.0/Double(tracks.count)
            for run in tracks.indices {
                let x=66+Double(run)*width
                view(a,p,run,x,60,width-18,stop==0 ? 620:316)
                if stop>0 {
                    if tracks[run].sites.trace {
                        trace(a,p,run,0,x+3,391,width-25,81,false)
                        trace(a,p,run,1,x+3,532,width-25,81,true)
                    } else {trace(a,p,run,1,x+3,400,width-25,209,true)}
                }
            }
        }
    }

    private func view(_ a:Canvas,_ p:Phosphor,_ index:Int,_ x:Double,_ y:Double,_ w:Double,_ h:Double) {
        let t=tracks[index],row=t.frames[frame],big=single != nil
        let cx=x+w/2,cy=y+h/2
        let scale=min(w*(big ? 0.35:0.414),h*0.408)/radius
        field(a,p,x,y,w,h)
        let source=t.name
        let title=String(format:"R%02d",index+1)
        let label=big ? title+"   "+short(source,27):title
        a.text(label,x+14,y+9,p.ink,big ? 26:24)
        let n=t.numbers[frame]+1
        let stamp=stop==0 ? "\(row.count) SITES":("F"+String(n)+" / "+String(t.sourceCount))
        a.text(stamp,x+w-11,y+11,p.dim,big ? 24:21,1)
        let c=NSGraphicsContext.current!.cgContext
        row.withUnsafeBytes { ptr in
            // SIMD3 has a fourth padding lane on Apple Silicon.
            let values=ptr.bindMemory(to:Float.self)
            GlowTrace(c,values.baseAddress!,t.links,Int32(row.count),cx,cy,scale,angle,pitch,radius,big,p.ink,p.bg)
        }
        let target=(big ? 75.0:48.0)/scale
        let step=pow(10,floor(log10(target)))
        let units=step * (target/step>=5 ? 5 : target/step>=2 ? 2:1)
        let u=x+w-(big ? 195:135),v=y+h-23
        a.line(u,v,u+units*scale,v,p.dim,2)
        for x1 in [u,u+units*scale] {a.line(x1,v-4,x1,v+4,p.dim,1.6)}
        a.text(fmt(units/10,3)+" nm",u+units*scale+9,v-12,p.dim,big ? 23:19)
        let detail=stop==0 ? (t.sites.trace ? "\(t.sites.labels.count) CHAINS":"POINT CLOUD") :
            (t.numbers.count<t.sourceCount ? "SAMPLED":t.sites.trace ? (big ? "\(row.count) SITES":short(source,11)):"POINTS")
        a.text(detail,x+12,y+h-35,p.dim,big ? 22:19)
        // Chain IDs use projected anchors. Sort each side to keep leaders apart.
        guard t.sites.trace,t.sites.labels.count<=8 else {return}
        let starts=row.indices.filter{$0==0 || t.sites.chain[$0] != t.sites.chain[$0-1]}
        var anchors=[(String,Double,Double)]()
        for (j,start) in starts.enumerated() {
            let last=j+1<starts.count ? starts[j+1]:row.count
            let r=row[start+(last-start)/2]
            let vx=Double(r.x),vy=Double(r.y),vz=Double(r.z)
            let px=cx+scale*(cos(angle)*vx+sin(angle)*vz)
            let py=cy-scale*(cos(pitch)*vy-sin(pitch)*(cos(angle)*vz-sin(angle)*vx))
            anchors.append((t.sites.labels[j],px,py))
        }
        for sign in [-1.0,1.0] {
            let side=anchors.filter{($0.1<cx ? -1.0:1.0)==sign}.sorted{$0.2<$1.2}
            for (j,pt) in side.enumerated() {
                let dx=x+(sign<0 ? (big ? 62:17):w-(big ? 62:17))
                let dy=cy+(Double(j)-Double(side.count-1)/2)*min(h*0.235,(h-72)/Double(side.count))
                let pts=[CGPoint(x:dx-sign*(big ? 20:11),y:dy),CGPoint(x:dx-sign*(big ? 70:23),y:dy),CGPoint(x:pt.1,y:pt.2)]
                path(pts,p.bg,3.1);path(pts,p.dim,1.2)
                disc(pt.1,pt.2,3.6,p.bg);disc(pt.1,pt.2,2.2,p.ink)
                a.text(pt.0,dx,dy-(big ? 15:12),p.ink,big ? 28:21,0.5)
            }
        }
    }
    private func field(_ a:Canvas,_ p:Phosphor,_ x:Double,_ y:Double,_ w:Double,_ h:Double) {
        let cx=x+w/2,cy=y+h/2
        if grid {
            let step:Double=w<400 ? 32:48
            for j in -9...9 {
                let offset=step*Double(j)
                if abs(offset)<w/2 {a.line(cx+offset,y,cx+offset,y+h,p.grid,0.8)}
                if abs(offset)<h/2 {a.line(x,cy+offset,x+w,cy+offset,p.grid,0.8)}
            }
            let r=min(w,h)*(w>400 ? 0.462:0.47)
            circle(cx,cy,r,p.grid,1.2)
            if w>400 {circle(cx,cy,r*0.67,p.grid,0.8)}
            for j in 0..<72 {
                let t=Double(j)*Double.pi/36
                let m=r-(j%9==0 ? 10.0 : j%3==0 ? 5.0:2.0)
                a.line(cx+m*cos(t),cy+m*sin(t),cx+r*cos(t),cy+r*sin(t),
                       j%9==0 ? p.rule:p.grid,1.35)
            }
        }
        for dx in [-1.0,1.0] {
            for dy in [-1.0,1.0] {
                let u=cx+dx*w/2,v=cy+dy*h/2
                a.line(u,v,u-15*dx,v,p.rule,2)
                a.line(u,v,u,v-15*dy,p.rule,2)
            }
        }
    }
    private func trace(_ a:Canvas,_ p:Phosphor,_ run:Int,_ field:Int,_ x:Double,_ y:Double,_ w:Double,_ h:Double,_ axis:Bool) {
        let t=tracks[run],big=single != nil,top=y+42
        let ys=history[run][field],(low,high)=limits[field]
        let value=field==0 ? String(Int(ys[frame])):String(format:"%.3f",ys[frame])
        let left=x+(field==0 ? 47:59),span=x+w-left-10
        a.text(field==0 ? "Contacts":"Rg / nm",x+1,y+3,p.ink,big ? 28:24)
        a.text(value,x+w-4,y,p.ink,big ? 31:28,1)
        for j in 0...2 {
            let frac=Double(j)/2,yy=top+h*(1-frac)
            let z=low+(high-low)*frac
            let label=field==0 ? fmt(z.rounded(),4):String(format:"%.3f",z)
            a.text(label,left-6,yy-10,p.dim,min(19,2*(left-x-6)/Double(label.count)),1)
            if grid || j==0 {a.line(left,yy,left+span,yy,j==0 ? p.rule:p.grid,1.1,j>0)}
        }
        if grid {
            for j in 0...8 {let tx=left+span*Double(j)/8;a.line(tx,top,tx,top+h,p.grid,1,true)}
        }
        if axis {
            a.text("1",left,top+h+7,p.dim,20,0.5)
            a.text("Frame",left+span/2,top+h+7,p.dim,20,0.5)
            a.text(String(t.sourceCount),left+span,top+h+7,p.dim,20,1)
        }
        let pts=ys.indices.map{i in
            CGPoint(x:left+span*Double(t.numbers[i])/Double(t.sourceCount-1),y:top+h-h*(ys[i]-low)/(high-low))
        }
        let q=pts[frame]
        path(pts,p.rule,1.25)
        path(Array(pts[0...frame]),p.ink,1.7)
        a.line(q.x,top-1,q.x,top+h,p.dim,1.05)
        disc(q.x,q.y,3.5,p.ink)
    }
    func scope(_ mode:Int,_ zoom:Int,_ theme:Theme)->NSImage {
        let img=NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:688,pixelsHigh:688,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:32)!
        NSGraphicsContext.saveGraphicsState()
        let ctx=NSGraphicsContext(bitmapImageRep:img)!.cgContext
        NSGraphicsContext.current=NSGraphicsContext(cgContext:ctx,flipped:true)
        ctx.translateBy(x:0,y:688);ctx.scaleBy(x:2,y:-2);ctx.clear(CGRect(x:0,y:0,width:344,height:344))
        let a=Canvas(theme),hi=a.white,ink=a.white.withAlphaComponent(0.91)
        let glow=NSShadow();glow.shadowOffset = .zero;glow.shadowColor=ink.withAlphaComponent(0.78)
        glow.shadowBlurRadius=3.5;glow.set()
        let heading=["Rg / nm","Contacts","Rg distribution","Mean Rg / nm","Frame","Source"]
        a.text(heading[mode],172,44,hi,23,0.5)
        for (j,i) in active.enumerated() {
            let y=166+Double(2*j-active.count+1)*33,t=tracks[i]
            let field=mode==1 ? 0:1
            let vals=history[i][field],(lo,high)=limits[field]
            let start=max(0,frame-max(2,stop/zoom))
            let slice=vals[start...frame]
            var value=String(format:"%.3f",vals[frame])
            a.text("R0\(i+1)",47,y-13,ink,21)
            if mode==5 {
                a.text(short(t.name,17),178,y-12,hi,21,0.5);continue
            } else if mode==4 {
                a.text("\(t.numbers[frame]+1) / \(t.sourceCount)",180,y-13,hi,22,0.5);continue
            } else if mode==1 && !t.sites.trace {
                a.text("POINT CLOUD",176,y-13,ink,21,0.5);continue
            } else if mode==2 {
                var bins=[Int](repeating:0,count:22)
                for v in slice {bins[min(21,Int((v-lo)/(high-lo)*22))]+=1}
                let m=Double(bins.max()!)
                for (k,count) in bins.enumerated() {
                    let h=37*Double(count)/m
                    a.fill(86+Double(k)*5.6,y+18-h,3.5,h,ink)
                }
            } else {
                let points=slice.enumerated().map{k,v in
                    CGPoint(x:86+Double(k)*122/Double(max(slice.count-1,1)),y:y+19-(v-lo)/(high-lo)*38)
                }
                a.line(86,y+20,208,y+20,ink.withAlphaComponent(0.45),1)
                path(points,ink,1.6)
                let q=points.last!
                disc(q.x,q.y,2.9,hi)
                if mode==1 {value=String(Int(vals[frame]))}
                if mode==3 {value=String(format:"%.3f",slice.reduce(0,+)/Double(slice.count))}
            }
            a.text(value,286,y-12,hi,21,1)
        }
        let t=tracks[active[0]]
        var label=playing ? "PLAY":"HOLD"
        if single != nil && !t.ps.isEmpty {label=fmt(Double(t.ps[frame])/1000,5)+" ns"}
        else if stop==0 {label="STATIC"}
        else if synthetic {label="SIM / "+label}
        a.text(label,172,273,ink,22,0.5)
        NSGraphicsContext.restoreGraphicsState()
        let scope=NSImage(size:NSSize(width:344,height:344))
        scope.addRepresentation(img)
        return scope
    }
}
