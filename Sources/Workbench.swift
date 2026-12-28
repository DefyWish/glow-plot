import AppKit

enum Page {case files, sheet, graph, report, help}
struct Entry {
    var url:URL,dir:Bool,size:Int,stamp:String
    var label:String { url.lastPathComponent+(dir ? "/" : "") }
}
struct Choice {
    var label:String, action:String
    init(_ label:String,_ action:String){self.label=label;self.action=action}
}
func splitCommand(_ text:String) throws -> [String] {
    var result=[String](),word="",quote:Character?,escape=false
    for ch in text {
        if escape {word.append(ch);escape=false}
        else if ch=="\\" {escape=true}
        else if let q=quote {if ch==q {quote=nil} else {word.append(ch)}}
        else if ch=="\"" || ch=="'" {quote=ch}
        else if ch.isWhitespace { if !word.isEmpty {result.append(word);word=""} }
        else {word.append(ch)}
    }
    guard quote==nil,!escape else {throw Issue("Close quote or path")}
    if !word.isEmpty {result.append(word)}
    return result
}
func shellPath(_ path:String) -> String {
    if path.contains(where:{" '\"\\".contains($0)}) {
        return "\""+path.replacingOccurrences(of:"\\",with:"\\\\").replacingOccurrences(of:"\"",with:"\\\"")+"\""
    }
    return path
}

final class Desk {
    let glass:Glass, panel:Instruments, home:URL
    var folder:URL, entries=[Entry](), fileIndex=0, previous="ls -lh"
    var film:Molecular?
    var loading:BlockOperation?
    let importQueue:OperationQueue = {
        let queue=OperationQueue()
        queue.maxConcurrentOperationCount=1
        return queue
    }()
    var redraw:()->Void = {}
    var defaultGrid=true
    var previewFiles=false,sourceSize:Int?
    var beamKey="",beamTitle="",sourceFolder="",lastLight=3
    var book:Book? {didSet{beamKey=""}}
    var graph:Graph?,page=Page.files,back=Page.files,report=[String]()
    var row=0,col=0,offset=0,manual=false
    var cmd="",caret=0,marked="",history=[String](),hist=0,message="",failure=false
    var theme=Theme.color,style=Style.damaged,lastMono=Theme.red
    var plotPage:Int?
    var choices=[Choice](),menuTitle="",selected=0
    var inspect:Int?, sweep=0.0
    var undo=[Book](),redo=[Book](),dirty=false
    var confirm:String?,editing=false
    var current:String {
        if test && folder.path.hasPrefix(home.path) {return "~/GlowPlot"+folder.path.dropFirst(home.path.count)}
        return (folder.path as NSString).abbreviatingWithTildeInPath
    }
    let fm=FileManager.default
    let test:Bool
    var togglePanel:()->Void = {}
    var close:()->Void = {}
    init(_ glass:Glass,_ panel:Instruments,_ folder:URL,test:Bool) throws {
        self.glass=glass; self.panel=panel;self.test=test
        self.folder=folder;home=folder
        if !test {
            theme=Theme(rawValue:UserDefaults.standard.string(forKey:"theme") ?? "") ?? .color
            style=Style(rawValue:UserDefaults.standard.string(forKey:"style") ?? "") ?? .damaged
        }
        updateTheme(theme)
        try browse(folder)
    }
    var palettes:[Theme] {film == nil ? Theme.allCases:[.amber,.red,.green]}
    func cycleMono() {
        if film == nil {updateTheme(theme == .color ? lastMono:.color)}
        else {updateTheme(palettes[((palettes.firstIndex(of:theme) ?? 0)+1)%palettes.count])}
    }
    func updateTheme(_ value:Theme) {
        guard palettes.contains(value) else {return}
        theme=value
        if value != .color {lastMono=value}
        if !test && film==nil {UserDefaults.standard.set(value.rawValue,forKey:"theme")}
    }
    func url(_ path:String) -> URL {
        URL(fileURLWithPath:(path as NSString).expandingTildeInPath,relativeTo:folder).standardizedFileURL
    }
    func browse(_ url:URL) throws {
        let keys:Set<URLResourceKey>=[.isDirectoryKey,.isRegularFileKey,.fileSizeKey,.contentModificationDateKey]
        let list=try fm.contentsOfDirectory(at:url,includingPropertiesForKeys:Array(keys),options:[.skipsHiddenFiles])
        let clock=DateFormatter();clock.locale=Locale(identifier:"en_US_POSIX");clock.dateFormat="HH:mm"
        var found=[Entry]()
        for u in list {
            guard let r=try? u.resourceValues(forKeys:keys),r.isDirectory==true || r.isRegularFile==true else {continue}
            found.append(Entry(url:u,dir:r.isDirectory==true,size:r.fileSize ?? 0,stamp:r.contentModificationDate.map(clock.string) ?? "--:--"))
        }
        entries=found.sorted{ $0.label.lowercased() < $1.label.lowercased() }
        beamKey="";folder=url.standardizedFileURL;fileIndex=0;page = .files
    }
    func load(_ u:URL, header:Bool?=nil) throws {
        var next:Book, loaded:Graph?
        guard (try u.resourceValues(forKeys:[.isRegularFileKey])).isRegularFile==true else {throw Issue("Select a regular file")}
        if u.pathExtension.lowercased()=="glow" {
            guard (try u.resourceValues(forKeys:[.fileSizeKey]).fileSize ?? 0)<128*1024*1024 else {throw Issue("Project exceeds 128 MB")}
            let p=try JSONDecoder().decode(Project.self,from:Data(contentsOf:u))
            guard p.version==1 else {throw Issue("Unknown project version")}
            next=p.book;try next.validate()
            if next.chart != nil {loaded=try Graph(next)}
            updateTheme(p.palette);style=p.style
        } else {
            let t=try Table.read(u,header:header)
            next=Book(name:u.lastPathComponent,table:t,selected:Array(t.numeric.prefix(2)),grid:defaultGrid)
        }
        sourceSize=(try? u.resourceValues(forKeys:[.fileSizeKey]))?.fileSize
        sourceFolder=test ? current:(u.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath
        book=next;graph=loaded;page=loaded == nil ? .sheet:.graph
        report=[];row=0;col=next.selected.first ?? 0;manual=false;dirty=false;undo=[];redo=[]
    }
    func replace(_ b:Book,show:Page) throws {
        let g=try b.chart.map{ _ in try Graph(b) }
        report=[]
        if let old=book {undo.append(old);if undo.count>24 {undo.removeFirst()}}
        redo=[];book=b;graph=g;page=show;dirty=true
        if show == .graph {sweep=ProcessInfo.processInfo.systemUptime}
    }
    func rewind(_ forward:Bool) throws {
        guard let current=book,let b=forward ? redo.last : undo.last else {throw Issue("History empty")}
        let g=try b.chart.map{ _ in try Graph(b) }
        if forward {undo.append(current);redo.removeLast()} else {redo.append(current);undo.removeLast()}
        report=[];book=b;graph=g;page=g==nil ? .sheet:.graph;dirty=true
    }
    func export(_ mode:Output) throws -> Data {
        guard let b=book,let g=graph else {throw Issue("Plot first: Ctrl+F")}
        let a=Canvas(theme)
        var img=a.bitmap{g.draw(a,b,full:true)}
        if mode != .raw {img=glass.printCRT(img,style)}
        if mode == .console {refreshScope(export:true);img=withPanel(img,panel);refreshScope()}
        guard let data=img.representation(using:.png,properties:[:]) else {throw Issue("PNG failed")}
        return data
    }
    func write(_ data:Data,_ dest:URL,_ force:Bool) throws {
        if data.count>128*1024*1024 {throw Issue("Output exceeds 128 MB")}
        if force {try data.write(to:dest,options:.atomic)}
        else {try data.write(to:dest,options:.withoutOverwriting)}
        let shortPath=(dest.path as NSString).abbreviatingWithTildeInPath
        message="Saved  "+(cells(shortPath)>57 ? dest.lastPathComponent : shortPath)
    }
    func execute(_ text:String) throws {
        var args=try splitCommand(text)
        guard !args.isEmpty else {return}
        let name=args.removeFirst().lowercased(),force=name.hasSuffix("!")
        let op=force ? String(name.dropLast()):name
        if ["cd","files","ls","open","open0","open1","demo"].contains(op),args.count==1, args[0].hasPrefix("file://"), let u=URL(string:args[0]),u.isFileURL {args=[u.path]}
        let path=args.joined(separator:" "),sub=args.first?.lowercased() ?? ""
        if let t=film {
            if op=="grid" {
                t.grid=sub.isEmpty ? !t.grid:sub=="on"
                panel.click();return
            }
            if op=="export" {
                let mode=Output(rawValue:sub) ?? .console
                if Output(rawValue:sub) != nil {args.removeFirst()}
                let u=url(args.isEmpty ? "Glow-"+String(t.frame)+"-"+mode.rawValue+".png":args.joined(separator:" "))
                guard u.pathExtension.lowercased()=="png" else {throw Issue("Use .png extension")}
                if !force && fm.fileExists(atPath:u.path) {
                    if t.playing {t.toggle();t.syncSound(panel.muted)}
                    confirm=text;message="Replace "+short(u.lastPathComponent,26)+"? ENTER / ESC";return
                }
                var img=tapeBitmap(t,Canvas(theme),clean:true)
                if mode != .raw {img=glass.printCRT(img,style)}
                if mode == .console {img=withPanel(img,panel)}
                guard let png=img.representation(using:.png,properties:[:]) else {throw Issue("PNG failed")}
                try write(png,u,force);return
            }
            if op=="spin" {
                guard ["on","off",""].contains(sub) else {throw Issue("spin on / off")}
                let angle=t.angle
                t.spin=sub.isEmpty ? !t.spin:sub=="on"
                t.yaw+=angle-t.angle
                return
            }
            if op=="frame" {
                guard let n=Int(sub),n>0,n<=t.tracks[0].sourceCount else {throw Issue("Frame number out of range")}
                let nums=t.tracks[0].numbers
                let best=nums.indices.min{abs(nums[$0]+1-n)<abs(nums[$1]+1-n)}!
                t.seek(best)
                if nums[best]+1 != n {message="Nearest sampled frame: "+String(nums[best]+1)}
                return
            }
            if op=="metrics" {
                let u=url(path.isEmpty ? "measurements.csv":path)
                guard u.pathExtension.lowercased()=="csv" else {throw Issue("Use .csv extension")}
                if !force && fm.fileExists(atPath:u.path) {
                    confirm=text;message="Replace "+short(u.lastPathComponent,26)+"? ENTER / ESC";return
                }
                try write(t.measurements().csv(),u,force);return
            }
            if !["md","reel","scope","panel","theme","palette","style","glow","mono","lang","mute","quit","exit"].contains(op) {endMD()}
        }
        switch op {
        case "md":
            if args.isEmpty {try playDemo(nil)}
            else {try openMolecules(args.map{url($0)})}
        case "reel":
            guard sub.isEmpty || ["amber","red","green"].contains(sub) else {throw Issue("reel amber / red / green")}
            try playDemo(Theme(rawValue:sub))
        case "ls","files","cd","demo":
            let target=op=="demo" ? home : (op=="cd" && path.isEmpty ? fm.homeDirectoryForCurrentUser : path.isEmpty || path=="-lh" ? folder:url(path))
            try browse(target);previewFiles=true;previous=op=="ls" ? text:"cd "+target.lastPathComponent
        case "pwd":message=current
        case "open","open0","open1":
            guard !path.isEmpty else {throw Issue("open <file.csv>")}
            if op=="open" && ["pdb","ent","xtc","dcd"].contains(url(path).pathExtension.lowercased()) {
                try openMolecules([url(path)]);return
            }
            if dirty && !force {confirm=text;message="Unsaved changes. ENTER replaces / ESC cancels";return}
            try load(url(path),header:op=="open" ? nil:op=="open1")
        case "help","?":
            if page != .help && page != .report {back=page};page = .help;offset=0
        case "palette","glow","theme","style":
            if let p=Theme(rawValue:sub) {
                guard palettes.contains(p) else {throw Issue("amber / red / green")}
                updateTheme(p)
            }
            else if let s=Style(rawValue:sub) {
                style=s;if !test && film==nil {UserDefaults.standard.set(s.rawValue,forKey:"style")}
            } else {throw Issue(film == nil ? "color red amber green / normal worn damaged":"amber red green / normal worn damaged")}
        case "scope":try scopeCommand(sub,args.dropFirst().first ?? "")
        case "panel":togglePanel()
        case "grid":
            let enabled=sub.isEmpty ? !(book?.grid ?? defaultGrid):sub=="on"
            if var b=book {
                b.grid=enabled
                if b.chart != nil {try replace(b,show:page)}
                else {book=b}
            } else {defaultGrid=enabled}
            panel.click()
        case "lang":panel.toggle(1)
        case "mute":panel.toggle(2);film?.syncSound(panel.muted)
        case "mono":cycleMono()
        case "undo","redo":try rewind(op=="redo")
        case "exit","quit":close()
        default:
            guard var b=book else {throw Issue("Select a file or type help")}
            func columns(_ tokens:[String]) throws -> [Int] {
                if tokens.isEmpty {return b.selected}
                if tokens==["*"] {return b.table.numeric}
                let c=try tokens.map{try b.table.col($0)}
                guard Set(c).count==c.count else {throw Issue("Duplicate column")}
                return c
            }
            switch op {
            case "data","sheet":page = .sheet
            case "graph":
                guard graph != nil else {throw Issue("Plot first: Ctrl+F")};page = .graph
            case "select":
                b.selected=try columns(args);b.chart=nil;b.fit=false
                try replace(b,show:.sheet);manual=true;page = .sheet;col=b.selected.first ?? 0
            case "plot":
                guard let kind=Kind(rawValue:sub) else {throw Issue("Ctrl+F shows graph types")}
                var c=try columns(Array(args.dropFirst()))
                if args.count==1 && !manual {
                    if kind.groups {c=b.table.numeric}
                    if kind.single || kind == .bar {c=[col]}
                    if kind == .forest {c=Array(b.table.numeric.prefix(3))}
                    if [.volcano,.scatter,.line,.bland,.residual].contains(kind), c.count != 2 {c=Array(b.table.numeric.prefix(2))}
                    if kind == .km {
                        let group=b.table.names.firstIndex{["group","arm","组别","分组"].contains($0.lowercased())}
                        c=Array(b.table.numeric.filter{$0 != group}.prefix(2))
                        if let group,c.count==2 {c.append(group)}
                    }
                }
                if kind.single && args.count==1 {c=Array(c.prefix(1))}
                if kind.single && c.count != 1 {throw Issue("Select one numeric column")}
                b.selected=c;b.chart=kind;b.fit=false
                b.xrange=nil;b.yrange=nil;b.xlabel="";b.ylabel=""
                try replace(b,show:.graph)
            case "error":
                guard b.chart == .mean,let kind=ErrorBar(rawValue:sub) else {throw Issue("Mean plot: error sd / sem / ci")}
                b.errorBar=kind;try replace(b,show:.graph)
            case "ref":
                guard b.chart == .forest,let v=val(sub) else {throw Issue("Forest: ref 0 or ref 1")}
                b.reference=v;try replace(b,show:.graph)
            case "fit":
                guard ["linear","4pl","off",""].contains(sub) else {throw Issue("fit linear / fit 4pl / fit off")}
                if b.chart == nil {b.chart = .scatter;b.xrange=nil;b.yrange=nil}
                guard [.scatter,.line].contains(b.chart) else {throw Issue("Fit works on scatter or line plots")}
                b.fit=sub != "off";b.fourPL=sub=="4pl";try replace(b,show:.graph)
            case "predict","inverse":
                guard let graph,let v=val(sub) else {throw Issue("Fit first, then predict X or inverse Y")}
                message=try graph.predict(v,inverse:op=="inverse")
            case "params":
                guard let graph else {throw Issue("Fit a curve first")}
                report=try graph.parameters()
                if page != .report && page != .help {back=page};page = .report;offset=0
            case "stats","corr","welch","paired","anova":
                b.selected=try columns(args)
                let result=try statistics(b,op)
                if page != .report && page != .help {back=page};page = .report;report=result;offset=0
            case "title","xlabel","ylabel","xrange","yrange","bins":
                guard b.chart != nil else {throw Issue("Plot first: Ctrl+F")}
                if let kind=b.chart {
                    if kind == .corr && op != "title" {throw Issue("Matrix uses fixed scale and column names")}
                    if kind.groupedAxis && op=="xrange" {throw Issue("Group positions are fixed")}
                    if kind == .forest && (op=="yrange" || op=="ylabel") {throw Issue("Forest rows use sample IDs")}
                    if kind == .km && op=="xrange" && sub != "auto" && (val(sub) ?? 0)<0 {throw Issue("Time must be nonnegative")}
                }
                switch op {
                case "title":b.title=path
                case "xlabel":b.xlabel=path
                case "ylabel":b.ylabel=path
                case "bins":
                    if sub=="auto" {b.bins=nil}
                    else if let v=Int(sub),(2...80).contains(v) {b.bins=v}
                    else {throw Issue("bins 2..80 or auto")}
                default:
                    var r:[Double]?
                    if sub != "auto" {
                        let z=args.compactMap(val)
                        guard z.count==2,z[1]>z[0] else {throw Issue("Range: min max or auto")}
                        r=z
                    }
                    if op=="xrange" {b.xrange=r} else {b.yrange=r}
                }
                try replace(b,show:.graph)
            case "save","write","export","report":
                if op=="report" && report.isEmpty {throw Issue("Run stats or params first")}
                let stem=(b.name as NSString).deletingPathExtension
                var mode=Output.raw
                if op=="export",let m=Output(rawValue:sub) {mode=m;args.removeFirst()}
                let ext=op=="save" ? "glow" : op=="write" ? "csv":op=="report" ? "txt":"png"
                let suffix=op=="export" ? "-"+mode.rawValue : op=="write" ? "-edited":""
                let target=args.isEmpty ? stem+suffix+"."+ext : args.joined(separator:" ")
                let dest=url(target)
                guard dest.pathExtension.lowercased()==ext else {throw Issue("Use ."+ext+" extension")}
                if !force && fm.fileExists(atPath:dest.path) {
                    confirm=text;message="Replace "+short(dest.lastPathComponent,26)+"? ENTER / ESC";return
                }
                if op=="export" {try write(export(mode),dest,force)}
                if op=="write" {try write(b.table.csv(),dest,force)}
                if op=="report" {
                    let text=([b.name]+report).joined(separator:"\n")+"\n"
                    try write(Data(text.utf8),dest,force)
                }
                if op=="save" {
                    let data=try JSONEncoder().encode(Project(book:b,palette:theme,style:style))
                    try write(data,dest,force);dirty=false
                }
                if page == .files {try browse(folder)}
            default:throw Issue("Unknown command. Cmd+1 for help")
            }
        }
    }
}
