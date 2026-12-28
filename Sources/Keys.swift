import AppKit

extension Desk {
    func prompt(_ s:String="") {cmd=s;caret=s.count}
    func clearStatus() {message="";failure=false}
    func attempt(_ action:() throws->Void) {
        clearStatus()
        do {try action()} catch {message=error.localizedDescription;failure=true}
    }
    func submit(_ text:String) {
        if loading != nil {loading?.cancel();loading=nil}
        plotPage=nil;choices=[];editing=false;prompt();confirm=nil
        let op=text.split(separator:" ").first?.lowercased() ?? ""
        if !["scope","export","export!","glow","grid","lang","mute","mono"].contains(op) {inspect=nil}
        if history.last != text {history.append(text)}
        hist=history.count
        attempt {try execute(text)}
    }
    func insert(_ string:String) {
        guard confirm==nil,choices.isEmpty else {return}
        clearStatus()
        let paste=tidy(string)
        if tapeKey(paste) {return}
        if paste==" " && page == .sheet && cmd.isEmpty && !editing {
            guard var b=book else {return}
            if !manual {b.selected=[];manual=true}
            if let i=b.selected.firstIndex(of:col) {b.selected.remove(at:i)} else {b.selected.append(col)}
            b.chart=nil;b.fit=false;attempt {try replace(b,show:.sheet)}
            return
        }
        guard cmd.count+paste.count<=8192 else {message="Command too long";failure=true;return}
        cmd.insert(contentsOf:paste,at:cmd.index(cmd.startIndex,offsetBy:caret))
        caret=min(cmd.count,caret+paste.count)
    }
    func menu(_ title:String,_ items:[Choice],_ position:Int=0) {
        choices=items;menuTitle=title;selected=position;clearStatus();prompt()
    }
    func chartMenu(_ index:Int) {
        let i=(index+Kind.pages.count)%Kind.pages.count
        plotPage=i
        let title=["PLOT   /   BASIC","PLOT   /   GROUPS","PLOT   /   ANALYSIS"][i]
        menu(title,Kind.pages[i].map { Choice($0.description,"plot "+$0.rawValue) })
    }
    func function(_ n:Int) {
        guard !editing,confirm==nil else {return}
        plotPage=nil;choices=[]
        switch n {
        case 1:submit("help")
        case 2:submit("data")
        case 3:chartMenu(0)
        case 4:
            menu("ANALYSIS",[Choice("Descriptive statistics","stats"),Choice("Pearson correlation","corr"),Choice("Welch t test","welch"),Choice("Paired t test","paired"),Choice("One-way ANOVA","anova"),Choice("4PL curve fit","fit 4pl"),Choice("Fitted parameters","params"),Choice("Predict Y from X",":predict "),Choice("Solve X from Y",":inverse ")])
        case 5:submit("fit linear")
        case 6:
            var items=[Choice("Toggle grid","grid"),Choice("Title",":title "),Choice("X label",":xlabel "),Choice("Y label",":ylabel "),Choice("X range / min max or auto",":xrange "),Choice("Y range / min max or auto",":yrange "),Choice("Histogram bins",":bins "),Choice("Remove fit","fit off")]
            if book?.chart == .mean {
                items=Array(items.prefix(3))+[items[4],Choice("Sample SD","error sd"),Choice("Standard error","error sem"),Choice("95% CI / Student t","error ci")]
            } else if book?.chart == .forest {
                items=[items[0],items[1],items[2],items[3],Choice("Reference at 0","ref 0"),Choice("Reference at 1","ref 1")]
            } else if book?.chart == .corr {items=Array(items.prefix(2))}
            else if let kind=book?.chart,Kind.pages.dropFirst().joined().contains(kind) {
                items=Array(items.prefix(5))
                if kind.groupedAxis {items.remove(at:3)}
            }
            menu("FIGURE",items)
        case 7:menu(film == nil ? "COLOR":"PHOSPHOR",palettes.map{Choice($0 == .color ? "COLOR":$0.rawValue.uppercased(),"glow "+$0.rawValue)},palettes.firstIndex(of:theme) ?? 0)
        case 8:menu("GLASS",Style.allCases.map{Choice($0.rawValue.uppercased(),"glow "+$0.rawValue)},Style.allCases.firstIndex(of:style) ?? 0)
        case 9:menu("EXPORT   /   PNG",[Choice("RAW       chart only","export raw"),Choice("CRT       curved glass","export crt"),Choice("CONSOLE   with instruments","export console")])
        case 10:submit("files")
        default:break
        }
    }
    func complete() {
        if cmd.isEmpty {if page == .files {prompt(selectedPath)};return}
        let parts=cmd.split(separator:" ",maxSplits:1,omittingEmptySubsequences:false)
        if parts.count==1 {
            let words="reel md metrics spin frame open open0 open1 cd ls files pwd demo help data select plot error ref fit params predict inverse stats corr paired welch anova graph scope grid bins theme glow style panel lang mute title xrange yrange xlabel ylabel export save write undo redo".split(separator:" ")
            if let w=words.first(where:{$0.hasPrefix(cmd)}) {prompt(String(w)+" ")}
            return
        }
        if parts[0]=="plot" {
            let matches=Kind.allCases.map{$0.rawValue}.filter{$0.hasPrefix(parts[1])}
            if matches.count==1 {prompt("plot "+matches[0]+" ")}
            else {message=matches.joined(separator:" ")}
            return
        }
        let path=String(parts[1]).trimmingCharacters(in:CharacterSet(charactersIn:"\"'"))
        let slash=path.lastIndex(of:"/").map{path.index(after:$0)} ?? path.startIndex
        let dir=String(path[..<slash]),name=String(path[slash...])
        let base=dir.isEmpty ? folder:url(dir)
        let files=(try? fm.contentsOfDirectory(atPath:base.path)) ?? []
        let options=files.filter{$0.lowercased().hasPrefix(name.lowercased()) && !$0.hasPrefix(".")}.sorted()
        if options.isEmpty {message="No match";return}
        var common=options[0]
        for opt in options.dropFirst() {common=common.commonPrefix(with:opt)}
        var isDir:ObjCBool=false
        if options.count==1 && fm.fileExists(atPath:base.appendingPathComponent(common).path,isDirectory:&isDir) && isDir.boolValue {common+="/"}
        if options.count>1 {message=options.prefix(4).joined(separator:"  ")}
        prompt(parts[0]+" "+shellPath(dir+common))
    }
    var selectedPath:String {
        guard entries.indices.contains(fileIndex) else {return ""}
        let e=entries[fileIndex]
        return (e.dir ? "cd ":"open ")+shellPath(e.label)
    }
    func key(_ k:String) {
        clearStatus()
        if let saved=confirm {
            confirm=nil
            if k=="return" {
                if let i=saved.firstIndex(of:" ") {submit(String(saved[..<i])+"!"+String(saved[i...]))}
                else {submit(saved+"!")}
            }
            return
        }
        if !choices.isEmpty {
            if let p=plotPage,["left","right","tab","pgup","pgdown"].contains(k) {
                chartMenu(p+(k=="left" || k=="pgup" ? -1:1));return
            }
            if k=="esc" {choices=[];plotPage=nil}
            else if k=="up" || k=="down" {
                selected=(selected+choices.count+(k=="up" ? -1:1))%choices.count
            } else if k=="return" || (1...choices.count).contains(Int(k) ?? 0) {
                let action=choices[Int(k).map{$0-1} ?? selected].action
                choices=[];plotPage=nil
                if action.hasPrefix(":") {prompt(String(action.dropFirst()))} else {submit(action)}
            }
            return
        }
        if tapeKey(k) {return}
        if k=="esc" {
            if inspect != nil {inspect=nil;return}
            if editing || !cmd.isEmpty {editing=false;prompt();return}
            switch page {
            case .help,.report:page=back
            case .graph:page = .sheet
            case .sheet:submit("files")
            case .files:break
            }
            return
        }
        if k=="edit",film==nil,page == .sheet,let b=book {editing=true;prompt(b.table.rows[row][col]);return}
        if k=="return" {
            if editing,var b=book {
                b.table.rows[row][col]=cmd;b.chart=nil;b.fit=false
                attempt {try replace(b,show:.sheet)};editing=false;prompt()
            } else if !cmd.isEmpty {submit(cmd)}
            else if page == .files && !selectedPath.isEmpty {submit(selectedPath)}
            else if page == .sheet {function(3)}
            return
        }
        if k=="tab" && !editing {complete();return}
        if k=="clear" {prompt();return}
        if k=="delete" || k=="forward" {
            if k=="delete" && film==nil && cmd.isEmpty && page == .files && !editing {submit("cd ..");return}
            let idx=caret-(k=="delete" ? 1:0)
            if idx>=0 && idx<cmd.count {
                cmd.remove(at:cmd.index(cmd.startIndex,offsetBy:idx));caret=idx
            }
            return
        }
        if k=="prev" || k=="next" || (!cmd.isEmpty && (k=="up" || k=="down") && !editing) {
            hist=max(0,min(history.count,hist+((k=="prev" || k=="up") ? -1:1)))
            prompt(hist<history.count ? history[hist]:"");return
        }
        if !cmd.isEmpty || editing {
            if k=="left" {caret=max(0,caret-1)}
            if k=="right" {caret=min(cmd.count,caret+1)}
            if k=="home" {caret=0}
            if k=="end" {caret=cmd.count}
            return
        }
        let delta=["up":-1,"down":1,"pgup":-8,"pgdown":8,"home":-10000000,"end":10000000][k] ?? 0
        switch page {
        case .files:
            if delta != 0 {previewFiles=true}
            if k=="left" {submit("cd ..")}
            if k=="right" {key("return")}
            fileIndex=max(0,min(entries.count-1,fileIndex+delta))
        case .sheet:
            guard let b=book else {return}
            row=max(0,min(b.table.rows.count-1,row+delta))
            col=max(0,min(b.table.names.count-1,col+(k=="left" ? -1:k=="right" ? 1:0)))
        case .report,.help:offset=max(0,min((page == .report ? report.count:helpLines.count)-13,offset+delta))
        case .graph:
            guard let g=graph else {break}
            let n=book?.chart == .heatmap ? g.heat.count:book?.chart == .box ? g.boxes.count:g.points.count
            guard n>0 else {break}
            if k=="left" || k=="right" {
                let dir=k=="left" ? -1:1
                inspect=((inspect ?? (dir>0 ? -1:0))+n+dir)%n
            } else if k=="home" {inspect=0}
            else if k=="end" {inspect=n-1}
        }
    }
}

let helpLines=[
"Cmd+P  Molecular demo    Cmd+O  Open files",
"md file.pdb [a.xtc b.dcd c.xtc]    Drag to turn",
"reel green    Space play/pause   Esc return",
"metrics out.csv    frame 12    spin off",
"0 compare  1/2/3 solo  LR step  Up/Dn 10 frames",
"^F  Ctrl+F  Plot      ^G  Ctrl+G  Color",
"1 Color    2 Red    3 Amber    4 Green",
"FILES    Arrows + ENTER     Backspace goes up",
"ls   cd <dir>   pwd   demo   open <file>",
"open0 no header    open1 force header    TAB complete",
"F2  WORKSHEET      SPACE select / deselect columns",
"First SPACE begins a new selection.  Return: plot",
"select A B     select *      Ctrl+E edits current cell",
"^F  Left / Right to change plot pages (1-3)",
"    plot scatter A B    line / bar / hist / box",
"    plot violin *    strip / mean / paired / density",
"    plot ecdf *      error sd / sem / ci (mean)",
"    plot corr *      plot qq A     plot residual A B",
"    plot bland A B   plot forest A B C    ref 0 or 1",
"    plot km A B [C]    time  event (1/0)  [group]",
"    plot volcano A B    X=log2FC  Y=p or q (0,1]",
"    cutoffs |X| >= 1, Y <= 0.05    + left, [] right",
"    plot heatmap *      raw values / black = missing",
"    plot pca *          centered columns, rows=samples",
"F4  stats *    paired A B    welch A B    anova *",
"    corr A B   Pearson     F5 fit linear / fit off",
"    fit 4pl    params    predict 100    inverse 0.35",
"F6  grid   title TEXT   xlabel TEXT   ylabel TEXT",
"    xrange 0 600     yrange auto    bins 12",
"^G  glow color / red / amber / green",
"F8  glow normal / worn / damaged",
"    Left / Right read graph points. Esc ends reading.",
"F9  export raw / crt / console [file.png]",
"    save name.glow    write copy.csv    report out.txt",
"F10 files    Ctrl+P/N history     Ctrl+U clear",
"Cmd+1..9 = F1..9    Cmd+0 files   Cmd+O open",
"Cmd+Z undo    Cmd+Shift+Z redo    Cmd+S save",
"panel    mono    lang    mute     Esc returns",
"Cmd+[ / ]   mode     Cmd+- / =   zoom   Cmd+D power",
"Cmd+; / '   light    Cmd+K hold  Cmd+G grid",
"scope auto / trace / dist / stat / cursor / file",
"scope zoom 1|2|4|8   scope light 0..4    scope off",
"scope on    scope hold    scope live    Cmd+L labels",
"Paths with spaces: double quotes. ~ is your home.",
"CSV / TSV UTF-8. Empty & nonnumeric cells skipped.",
"Plots: -N in header counts omitted observations.",
"Lines join complete pairs in input order."
]
