import AppKit
extension Desk {
    func screen() -> NSBitmapImageRep {
        if let t=film {return tapeBitmap(t,Canvas(theme))}
        refreshScope()
        let a=Canvas(theme)
        return a.bitmap {
            switch page {
            case .files: drawFiles(a)
            case .sheet: if let b=book {drawSheet(a,b)}
            case .graph:
                if let b=book {graph?.draw(a,b,full:false,inspect:inspect)}
                let canRead=book?.chart == .heatmap || book?.chart == .box || !(graph?.points.isEmpty ?? true)
                let canFit=book?.chart == .line || book?.chart == .scatter
                a.hints([("Cmd+2","Data"),canFit ? ("Cmd+5","Fit"):("^F","Plot"),("^G","Color"),("Cmd+6","Axes"),("Cmd+9","Export"),canRead ? ("←→","Read"):("ESC","Back")])
            case .help,.report:
                let lines=page == .help ? helpLines:report
                a.header(page == .help ? "Cmd+1":(book?.name ?? ""),String(format:"%02d / %02d",offset+1,lines.count))
                for (i,s) in lines.dropFirst(offset).prefix(13).enumerated() {
                    let ink: NSColor = page == .help ? (s.hasPrefix("F") ? a.gold:a.white) : (s.hasPrefix("p ") ? a.green:s.hasPrefix("N ") || i==0 ? a.gold:a.white)
                    a.text(short(s,63),77,132+Double(i)*35,ink,27)
                }
                a.hints([("UP/DN","Scroll"),("Cmd+2","Data"),("ESC","Back")])
            }
            if !choices.isEmpty {drawMenu(a);return}
            if page == .graph,let g=graph,let index=inspect,g.boxes.indices.contains(index),message.isEmpty,cmd.isEmpty {
                let v=g.boxes[index]
                a.text(short(g.labels[index],14)+"   Q1 "+fmt(v[1])+"  MED "+fmt(v[2])+"  Q3 "+fmt(v[3]),78,604,a.green,25)
            } else if page == .graph, let g=graph,let index=inspect,g.points.indices.contains(index),message.isEmpty,cmd.isEmpty {
                let p=g.points[index]
                let lab=g.labels.indices.contains(index) && g.mode=="BAR" ? g.labels[index] : fmt(p.0,8)
                let id=g.tags.indices.contains(index) ? short(g.tags[index],13) : "#"+String(index+1)
                let info=g.readings.indices.contains(index) ? g.readings[index] : id+"    X = "+lab+"    Y = "+fmt(p.1,8)
                a.text(short(info,65),78,604,a.green,26)
            } else if !message.isEmpty {
                a.fill(72,593,883,50,a.bg)
                a.text(short(message,65),77,605,failure ? a.red:a.green,26)
            } else {
                let placeholder=cmd.isEmpty && !editing && marked.isEmpty && page == .files
                var left=placeholder ? selectedPath:String(cmd.prefix(caret))+marked
                if left.count>50 {left=String(left.suffix(50))}
                let right=String(cmd.dropFirst(caret))
                while cells(left)>50 {left.removeFirst()}
                let x=144+Double(cells(left))*15
                a.text(editing ? "SET":">>>",75,602,a.red,30)
                a.text(left,144,602,placeholder ? a.gold:a.white,30)
                a.fill(x,603,15,29,a.red)
                if let ch=right.first {
                    a.text(String(ch),x,602,a.bg,30)
                    a.text(short(String(right.dropFirst()),max(0,Int((930-x)/15))),x+15,602,a.white,30)
                }
            }
        }
    }
    func drawFiles(_ a:Canvas) {
        a.text("[operator@GLOW]",75,78,a.red,28)
        var path=current
        if cells(path)>43 {while cells(path)>41 {path.removeFirst()};path=".."+path}
        a.text(path,304,78,a.gold,28)
        a.text(">>>",75,118,a.red,28);a.text(short(previous,52),144,118,a.white,28)
        a.text("FILE",137,177,a.gold,27);a.text("SIZE",764,177,a.gold,27,1);a.text("TIME",919,177,a.gold,27,1)
        let start=max(0,min(fileIndex-4,entries.count-10))
        if entries.isEmpty {a.text("Empty directory   /   BACKSPACE to go up",92,336,a.dim,26)}
        for i in start..<min(entries.count,start+10) {
            let entry=entries[i],y=217+Double(i-start)*36,active=i==fileIndex
            if active {a.fill(89,y-2,853,33,a.gold.withAlphaComponent(0.83));a.text(">",103,y,a.bg)}
            let col=active ? a.bg : entry.dir ? a.green:a.white
            a.text(short(entry.label,34),137,y,col)
            let s=entry.size
            let str=entry.dir ? "<DIR>" : s<1024 ? "\(s) B" : s<1048576 ? String(format:"%.1fK",Double(s)/1024):String(format:"%.1fM",Double(s)/1048576)
            a.text(str,764,y,col,26,1);a.text(entry.stamp,919,y,col,26,1)
        }
        a.hints([("Cmd+1","Help"),("^G","Color"),("↑↓","Select"),("TAB","Complete"),("ENTER","Open"),("Cmd+P","MD")])
    }
    func drawSheet(_ a:Canvas,_ b:Book) {
        let t=b.table,n=t.names.count,m=t.rows.count
        a.header((dirty ? "* ":"")+b.name,"\(m) ROWS   \(n) COLS")
        let total=min(n,4),first=max(0,min(col-2,n-total)),s=max(0,min(row-3,m-8)),count=min(m,8)
        let top=139.0,ht=42.0,left=73.0,idx=95.0,w=(878-idx)/Double(total)
        let bottom=top+Double(count+2)*ht
        a.rect(left,top,878,bottom-top,a.lineColor,1)
        for j in 1..<(count+2) {
            let y=top+Double(j)*ht
            a.line(left,y,951,y,a.lineColor,1)
        }
        let label:Double=26
        a.text("NO.",left+idx/2,top+7,a.white,label,0.5)
        for k in 0..<count {
            let str=String(format:"%02d",s+k+1)
            a.text(str,left+idx/2,top+ht*Double(k+2)+7,(s+k)==row ? a.red:a.dim,min(26,162/Double(str.count)),0.5)
        }
        for j in first..<(first+total) {
            let x=left+idx+Double(j-first)*w,mid=x+w/2
            let order=b.selected.firstIndex(of:j)
            let colr=order==0 ? a.gold:order==1 ? a.green:order != nil ? a.red:a.white
            let tag=t.id(j)
            let suffix=order.map{$0==0 ? " [X]":$0==1 ? " [Y]":" [\($0+1)]"} ?? ""
            a.line(x,top,x,bottom,a.lineColor,1)
            if order != nil { a.fill(x+1,top+1,w-2,ht-2,colr.withAlphaComponent(0.83)) }
            a.text(tag+suffix,mid,top+7,order != nil ? a.bg:colr,label,0.5)
            a.text(short(t.names[j],Int(w/12)-1),mid,top+ht+8,colr,24,0.5)
            for k in 0..<count {
                let v=t.rows[k+s][j],y=top+ht*Double(k+2)
                let str=short(v.isEmpty ? "--":v,Int(w/13)-1)
                a.text(str,mid,y+7,v.isEmpty ? a.red:colr,label,0.5)
                if k+s==row && j==col {a.rect(x+1,y+1,w-2,ht-2,a.red,3)}
            }
        }
        let cur=t.id(col)+"\(row+1) = "+t.rows[row][col]
        a.text(short(cur,35),75,566,a.red,25)
        a.hints([("SPACE","Select"),("^F","Plot"),("^G","Color"),("Cmd+4","Stats"),("^E","Edit"),("ESC","Files")])
    }
    func drawMenu(_ a:Canvas) {
        a.fill(0,0,1024,651,NSColor.black.withAlphaComponent(0.50))
        let h=Double(choices.count)*44+104,top=346-h/2
        a.fill(175,top,674,h,a.bg);a.rect(175,top,674,h,a.gold,2)
        a.text(menuTitle,211,top+19,a.red,30)
        if let n=plotPage {a.text("←  \(n+1)/3  →",815,top+21,a.gold,26,1)}
        a.line(204,top+58,819,top+58,a.lineColor)
        for (i,e) in choices.enumerated() {
            let y=top+77+Double(i)*44
            if i==selected {a.fill(201,y-4,622,38,a.gold.withAlphaComponent(0.83))}
            a.text("\(i+1)  "+e.label,216,y,i==selected ? a.bg:a.white,28)
        }
        a.fill(0,646,1024,122,a.bg)
        if plotPage != nil {a.hints([("←→","Page"),("↑↓","Select"),("ENTER","Plot"),("ESC","Cancel")])}
        else {a.hints([("↑↓","Select"),("ENTER","Apply"),("ESC","Cancel")])}
    }
}
