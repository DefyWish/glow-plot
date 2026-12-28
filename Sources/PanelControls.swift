import AppKit

final class PanelControls: Instruments {
    var adjust: ((String,String)->Void)?
    // The same coordinates and uniform scale as Panel.m, including letterboxing.
    private let centres=[NSPoint(x:74,y:585),NSPoint(x:235,y:544),NSPoint(x:396,y:585)]
    private let limits=[3,5,4]
    private var active:Int?, start=NSPoint.zero, initial=0, dragged=false
    private var wheelControl:Int?, wheelTime=0.0, travel=0.0

    private var scale:CGFloat {min(bounds.width/470,bounds.height/941)}
    private func location(_ event:NSEvent)->NSPoint {
        let p=convert(event.locationInWindow,from:nil)
        return NSPoint(x:235+(p.x-bounds.midX)/scale,y:470.5+(p.y-bounds.midY)/scale)
    }
    private func control(at p:NSPoint)->Int? {
        for i in centres.indices {
            let dx=p.x-centres[i].x,dy=p.y-centres[i].y
            if hypot(dx,dy) <= (i==1 ? 62:42) {return i}
            if dy<=12 && hypot(dx,dy)<=(i==1 ? 119:75) {return i}
            if abs(p.x-Double(81+i*154))<55 && (678...818).contains(p.y) {return 3+i}
        }
        return nil
    }
    override func acceptsFirstMouse(for event:NSEvent?)->Bool {true}
    override func resetCursorRects() {
        for i in centres.indices {
            let r:CGFloat=i==1 ? 59:40
            let c=centres[i]
            let box=NSRect(x:c.x-r,y:c.y-r,width:2*r,height:2*r)
            let lever=NSRect(x:Double(81+i*154)-50,y:678,width:100,height:140)
            for rect in [box,lever] {
                addCursorRect(NSRect(x:bounds.midX+(rect.minX-235)*scale,
                    y:bounds.midY+(rect.minY-470.5)*scale,width:rect.width*scale,height:rect.height*scale),cursor:.pointingHand)
            }
        }
    }
    private func value(_ i:Int)->Int {
        [magnification,selector,brightness,grid ? 1:0,held ? 1:0,english ? 1:0][i]
    }
    private func turn(_ i:Int,_ target:Int) {
        let step=min(max(0,target),i<3 ? limits[i]:1)
        guard step != value(i) else {return}
        switch i {
        case 0:adjust?("zoom",String(1<<step))
        case 1:adjust?(scopeModes[step],"")
        case 2:adjust?("light",String(step))
        default:adjust?(["grid","hold","lang"][i-3],"")
        }
    }
    private func mark(_ i:Int,_ p:NSPoint)->Int {
        let c=centres[i],inset:CGFloat=i==1 ? .pi/12:0
        let angle=atan2(max(0,c.y-p.y),c.x-p.x)
        return Int(((angle-inset)/(.pi-inset*2)*CGFloat(limits[i])).rounded())
    }
    override func mouseDown(with event:NSEvent) {
        start=location(event);active=control(at:start);dragged=false
        guard let i=active else {return}
        initial=value(i)
    }
    override func mouseDragged(with event:NSEvent) {
        guard let i=active else {return}
        let p=location(event),dx=p.x-start.x,dy=p.y-start.y
        if !dragged && hypot(dx,dy)*scale<3 {return}
        dragged=true
        if i>=3 {
            if abs(dy)>9 {turn(i,dy<0 ? 1:0)}
            return
        }
        let c=centres[i]
        if hypot(start.x-c.x,start.y-c.y)>(i==1 ? 34:23) && start.y<=c.y+12 {
            turn(i,mark(i,p))
        } else {
            let distance=abs(dx)>abs(dy) ? dx:-dy
            turn(i,initial+Int((distance/33).rounded()))
        }
    }
    override func mouseUp(with event:NSEvent) {
        defer {active=nil}
        guard let i=active,!dragged,control(at:location(event))==i else {return}
        if i>=3 {turn(i,1-initial);return}
        let c=centres[i],dx=start.x-c.x,dy=start.y-c.y
        if hypot(dx,dy)>(i==1 ? 58:38) && dy<=12 {
            turn(i,mark(i,start))
        } else if abs(dx)<8 {
            turn(i,(initial+1)%(limits[i]+1))
        } else {
            turn(i,initial+(dx>0 ? 1:-1))
        }
    }
    override func scrollWheel(with event:NSEvent) {
        guard let i=control(at:location(event)),i<3,event.momentumPhase.isEmpty else {return}
        let delta=event.scrollingDeltaY
        if delta==0 {return}
        if event.hasPreciseScrollingDeltas {
            if wheelControl != i || event.timestamp-wheelTime>0.3 || travel*delta<0 || event.phase.contains(.began) {travel=0}
            wheelControl=i;wheelTime=event.timestamp;travel+=delta
            guard abs(travel)>=20 else {return}
            travel=0
        }
        turn(i,value(i)+(delta>0 ? 1:-1))
    }
}
