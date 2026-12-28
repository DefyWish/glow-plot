import AppKit
extension Application {
    func runChecks() throws {
        let d=desk!,fm=FileManager.default,out=root!
        print("OUTPUT "+out.path);fflush(stdout)
        func check(_ result:Bool,_ msg:String) throws {if !result {throw Issue(msg)}}
        func send(_ cmd:String) throws {
            d.submit(cmd)
            try check(!d.failure,"\(cmd): "+d.message)
        }
        func snapshot(_ name:String) throws {
            let screen=d.glass.printCRT(d.screen(),d.style)
            let frame=withPanel(screen,d.panel)
            let png=frame.representation(using:.png,properties:[:])!
            try png.write(to:out.appendingPathComponent(name+".png"))
        }
        try checkPanelInput()
        for _ in 0..<16 {d.panel.tick()}
        try check(d.entries.first?.label=="BCA_standard.csv","Startup list")
        try snapshot("01-files")
        monitor.refresh()
        try check(monitor.displayedFrames>0,"Metal drawable")
        func event(_ key:UInt16,_ letters:String) {
            monitor.keyDown(with:NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:[],timestamp:0,windowNumber:win.windowNumber,context:nil,characters:letters,charactersIgnoringModifiers:letters,isARepeat:false,keyCode:key)!)
        }
        event(125,"\u{F701}")
        try check(d.fileIndex==1,"down")
        event(126,"\u{F700}")
        event(31,"o");event(35,"p");event(14,"e");event(45,"n");event(49," ");event(11,"B");event(48,"\t")
        try check(d.cmd=="open BCA_standard.csv","key completion: "+d.cmd)
        event(36,"\r")
        try check(d.page == .sheet,"keyboard input")
        func ctrl(_ letter:String) {
            let plot=letter=="f"
            let event=NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:.control,
                timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:win.windowNumber,
                context:nil,characters:plot ? "\u{06}":"\u{07}",charactersIgnoringModifiers:letter,
                isARepeat:false,keyCode:plot ? 3:5)!
            win.sendEvent(event)
        }
        ctrl("f")
        try check(d.plotPage==0 && d.choices.count==8 && d.cmd.isEmpty,"Ctrl+F plot menu")
        event(124,"\u{F703}")
        try check(d.plotPage==1,"Ctrl+F page navigation")
        event(53,"\u{1b}")
        for (n,color) in [(2,Theme.red),(3,.amber),(4,.green),(1,.color)] {
            ctrl("g")
            try check(d.choices.count==4 && d.menuTitle=="COLOR","Ctrl+G color")
            event([18,19,20,21][n-1],String(n))
            try check(d.choices.isEmpty && d.theme==color && d.page == .sheet,"Color shortcut")
        }
        event(99,"\u{F706}")
        try check(d.plotPage==0,"F3 still opens plots")
        event(53,"\u{1b}")
        try snapshot("shortcuts")
        print("PASS   Ctrl+F, Ctrl+G, four palettes, F3");fflush(stdout)

        d.key("right");for _ in 1...3 {d.key("down")}
        try check(d.book?.table.rows[d.row][d.col]=="0.350","B4")
        d.insert("plot scatter A B")
        try snapshot("02-table")
        d.key("return");d.function(5)
        guard let fit=d.graph?.fit else {throw Issue("No fit")}
        try check(abs(fit.slope-0.001)<1e-12 && abs(fit.intercept-0.05)<1e-12 && abs(fit.r2-0.9997714808)<1e-7,"fit")
        d.prompt("export BCA_standard.png");try snapshot("03-fit");d.prompt()
        try send("title 浓度标准曲线");try send("xlabel 浓度 (ug/mL)");try snapshot("zh");try send("title");try send("xlabel")
        for theme in Theme.allCases {
            try send("glow "+theme.rawValue)
            for mode in Output.allCases {
                let file=theme.rawValue+"-"+mode.rawValue+".png"
                try send("export "+mode.rawValue+" "+file)
                let img=NSBitmapImageRep(data:try Data(contentsOf:out.appendingPathComponent(file)))
                try check(img?.pixelsWide==(mode == .console ? 2816:2048) && img?.pixelsHigh==1536,"PNG size")
            }
        }
        try send("glow color")
        for _ in 0...3 {d.key("right")}
        try check(d.inspect==3 && d.graph?.tags[3]=="STD-3","Inspect")
        try snapshot("readout");d.key("esc");try send("save study.glow")
        d.submit("export raw color-raw.png")
        try check(d.confirm != nil,"Existing PNG")
        d.key("esc")
        try send("save study.glow");d.key("return")
        try check(!d.failure && d.confirm==nil,"Confirmed overwrite")
        try send("open Curve.csv");try send("fit 4pl")
        let curve=d.graph!.logistic!
        try check(abs(curve.mid-32)<1e-4 && abs(curve.hill-2.2)<1e-4,"4PL fit")
        try send("inverse 1");try check(d.message.contains("X = 32"),"4PL inverse: "+d.message)
        try send("predict 32");try snapshot("curve")
        try send("params");try snapshot("params")
        try send("report curve.txt")
        let txt=try String(contentsOf:out.appendingPathComponent("curve.txt"),encoding:.utf8)
        try check(txt.contains("4PL FIT"),"report txt")
        try send("open! Groups.csv")
        try send("stats *");try snapshot("stats")
        let table=d.book!.table
        let corr=try Regression(table.pairs(1,2))
        try check(abs(corr.r+0.10490003590691059)<1e-11,"Pearson")
        let bad=try? Regression([(1,2),(1,3)])
        try check(bad==nil,"Reject constant x")
        let w=try ttest(table,[1,2],paired:false),pair=try ttest(table,[1,2],paired:true)
        let an=try anova(table,[1,2,3])
        try check(abs(w.p/5.323775082223438e-08-1)<1e-8 && abs(pair.p/1.396240454252528e-05-1)<1e-8 && abs(an.p/1.1864857122348575e-13-1)<1e-8,"Reference statistics")
        let mat=try Table.read(out.appendingPathComponent("Matrix.csv"))
        let variance=try pca(mat,mat.numeric).1
        try check(abs(variance[0]-83.794542)<0.00001 && abs(variance[1]-6.343665)<0.00001,"PCA vs SVD")
        let edge=out.appendingPathComponent("quoted table.csv")
        try Data("\u{feff}ID,X,Y\r\n\"A,\"\"1\"\"\",1,\r\n\"multi\nline\",2,1\r\nC,3,3".utf8).write(to:edge)
        let quoted=try Table.read(edge)
        try check(quoted.rows[0][0]=="A,\"1\"" && quoted.rows[1][0]=="multi\nline" && quoted.pairs(1,2).count==2,"CSV quote / newline")
        try Data("X,Y\n0,3\n1,2,9".utf8).write(to:edge)
        try check((try? Table.read(edge))==nil,"Ragged CSV")
        try Data("X,Y\n0,3\n1,2".utf8).write(to:edge)
        try send("open \"quoted table.csv\"")
        try check(d.book?.table.rows.count==2,"Space in name")
        try send("open Groups.csv")
        try send("anova *");print(d.report)
        try send("welch A B");print(d.report)
        try send("paired A B");print(d.report)
        try send("corr A B");print(d.report)
        for op in ["plot box *","plot bar A","plot hist B","open! Signal.tsv","plot line A B","open! Matrix.csv","plot heatmap *","plot pca *","open! Effects.csv","plot volcano A B"] {
            try send(op)
            if op.hasPrefix("plot ") {try snapshot(String(op.split(separator:" ")[1]))}
        }
        try send("open! study.glow")
        try check(d.graph?.fit?.slope==fit.slope,"project roundtrip")
        d.function(2);d.key("edit");d.prompt("TEST");d.key("return")
        try check(d.book?.table.rows[0][1]=="TEST","edit")
        try send("undo");try check(d.book?.table.rows[0][1]=="0","undo")
        try send("redo");try check(d.book?.table.rows[0][1]=="TEST","redo")
        try send("undo");try send("write out.csv")
        let csv=try Table.read(out.appendingPathComponent("out.csv"))
        try check(csv.rows==d.book!.table.rows,"csv roundtrip")
        try send("cd 实验记录/1987-12-16");try send("ls")
        try check(d.entries.first?.label=="BCA_standard.csv","cd Chinese")
        try send("open! BCA_standard.csv")
        d.insert(" ");d.key("right");d.insert(" ");d.function(3);d.key("return")
        try check(d.page == .graph && d.graph?.points.count==7,"keyboard plot")
        try send("fit linear");try send("xrange -50 700");try send("yrange 0 0.8")
        d.function(9);try snapshot("export-menu");d.key("3")
        try check(fm.fileExists(atPath:d.url("BCA_standard-console.png").path),"export menu")
        try send("panel");try send("export console without.png");try send("panel")
        let hidden=NSBitmapImageRep(data:try Data(contentsOf:d.url("without.png")))
        try check((hidden?.colorAt(x:2300,y:50)?.alphaComponent ?? 0)>0.9,"Hidden instrument render")
        try send("glow normal");try snapshot("normal");try send("glow worn");try snapshot("worn")
        try send("glow damaged");d.function(1);try snapshot("help")
        d.key("esc");d.function(7);d.key("2")
        try check(d.theme == .red,"Keyboard theme")
        d.function(7);d.key("1")
        win.setContentSize(NSSize(width:1350,height:600));layout()
        try check(abs(monitor.bounds.width/monitor.bounds.height-4.0/3)<0.01,"Screen aspect")
        try check(abs(d.panel.bounds.width/d.panel.bounds.height-470.0/941)<0.01,"Panel aspect")
        monitor.refresh()
        try send("demo")
        try send("open! Replicates.csv")
        d.function(3);d.key("right")
        try snapshot("groups-menu");d.key("1")
        try check(d.book?.chart == .violin,"Group page")
        d.function(3);d.key("left");try snapshot("analysis-menu");d.key("esc")
        func close(_ a:Double,_ b:Double)->Bool {abs(a-b)<1e-7}
        func presentation(_ name:String) throws {
            guard let graph=d.graph,let book=d.book else {throw Issue("No chart")}
            for theme in Theme.allCases {
                d.updateTheme(theme)
                for mode in Output.allCases {
                    try autoreleasepool {
                        let png=try d.export(mode)
                        guard let image=NSBitmapImageRep(data:png) else {throw Issue("PNG failed")}
                        try check(image.pixelsHigh==1536 && image.pixelsWide==(mode == .console ? 2816:2048),"Size "+name)
                        if mode == .console || (theme == .color && name == "violin") {
                            let jpeg=image.representation(using:.jpeg,properties:[.compressionFactor:0.91])!
                            try jpeg.write(to:out.appendingPathComponent(name+"-"+theme.rawValue+"-"+mode.rawValue+".jpg"))
                        }
                    }
                }
            }
            d.updateTheme(.color)
            let saved=try JSONEncoder().encode(Project(book:book,palette:d.theme,style:d.style))
            let copy=try JSONDecoder().decode(Project.self,from:saved)
            try copy.book.validate()
            let again=try Graph(copy.book)
            try check(graph.points.count==again.points.count && graph.mode==again.mode,"Round trip: "+name)
            print("CHECK "+name);fflush(stdout)
        }
        for cmd in ["violin *","strip *","mean *","density *","ecdf *","qq A","paired A B C","bland A B","residual A B","corr *","forest A B C","km A B C"] {
            let name=String(cmd.split(separator:" ")[0])
            if name=="paired" {try send("open! Groups.csv")}
            if name=="bland" {try send("open! Readings.csv")}
            if name=="corr" {try send("open! Matrix.csv")}
            if name=="forest" {try send("open! Intervals.csv")}
            if name=="km" {
                try send("open! Survival.csv")
                d.function(3);d.key("left");d.key("6")
                try check(d.graph?.traces.count==2,"Detect Arm column")
                try send("plot km A B")
                try check(d.graph?.traces.count==1,"Explicit single KM curve")
            }
            try send("plot "+cmd)
            guard let g=d.graph else {throw Issue("No graph for "+cmd)}
            if name=="km" || name=="ecdf" {try check(g.ys.ticks==[0,0.2,0.4,0.6,0.8,1],"Probability axis")}
            switch name {
            case "violin":try check(close(g.points[0].1,10.083) && close(g.intervals[0].0,9.04275),"Violin median and Q1")
            case "strip":try check(g.points.count==192,"Raw points")
            case "mean":
                try send("error sem")
                try check(close(d.graph!.intervals[0].1-g.points[0].1,(g.intervals[0].1-g.points[0].1)/sqrt(48)),"SEM")
                try send("error ci")
                try check(close(d.graph!.intervals[0].0,9.603891612507057) && close(d.graph!.intervals[0].1,10.399775054159607),"Student CI")
            case "paired":try check(g.traces.count==10 && g.points.count==30,"Pairing")
            case "density":
                let v=g.traces[0].path
                var mass=0.0
                for j in 1..<v.count {mass+=(v[j].0-v[j-1].0)*(v[j].1+v[j-1].1)/2}
                try check(abs(mass-1)<0.002,"Density integral")
            case "ecdf":try check(g.points.last!.1==1 && g.traces.count==4,"ECDF")
            case "qq":try check(close(g.points[0].0,-2.3109913382574194),"Q-Q reference")
            case "residual":try check(close(g.points[0].1,2.085942488242985),"Residual")
            case "bland":try check(close(g.references[1],-5.227371243072951) && close(g.references[2],4.613371243072952),"Limits")
            case "corr":try check(close(g.heat[0][1]!,0.7098946395276196),"Pearson matrix")
            case "forest":try check(g.intervals[4].1 == -0.04 && g.labels[4]=="Central","Forest")
            case "km":try check(g.traces[0].marks.count==3 && close(g.points[4].1,0.6875) && close(g.points[10].1,0.2578125),"KM ties")
            default:break
            }
            try presentation(name)
        }
        try send("open! Signal.tsv")
        d.key("right")
        for _ in 0..<44 {d.key("down")}
        try snapshot("aux-sheet")
        let wave=d.auxiliary(.sheet)
        try check(wave.focus != nil && wave.footer.contains("B45"),"Worksheet trace")
        try send("scope zoom 4");try snapshot("aux-zoom")
        try check(d.auxiliary(.sheet).lines.first!.count==37,"Zoom on active row")
        try send("scope zoom 1");try send("scope dist")
        try snapshot("aux-dist")
        try check(d.auxiliary(.sheet).bars.count>8,"Distribution")
        try send("scope stat");try snapshot("aux-stat")
        try check(d.auxiliary(.sheet).notes.first=="N     150","Statistics")
        try send("scope cursor");try check(d.beamTitle=="CELL","Cell")
        try send("scope file");try snapshot("aux-file")
        try send("scope auto");try send("plot line A B")
        for _ in 0..<45 {d.key("right")}
        try snapshot("aux-line")
        try send("scope zoom 4")
        try check(d.inspect==44 && d.auxiliary(.graph).focus != nil,"Zoom tracking")
        try snapshot("aux-focus")
        try send("scope zoom 1");try send("scope hold")
        let held=d.panel.signalImage
        try send("open! Replicates.csv");try send("plot violin *")
        try snapshot("aux-hold")
        try check(d.panel.held && d.panel.signalImage === held,"Held trace after switching CSV")
        try send("scope off")
        try check(d.panel.brightness==0,"Off")
        try snapshot("aux-off")
        try send("scope on");try check(d.panel.signalImage === held && d.panel.brightness==3,"Power memory")
        try send("scope live");try check(d.beamTitle=="OBSERVED" && d.panel.signalImage !== held,"Live")
        try send("scope light 1");try check(d.panel.brightness==1,"Dim")
        try send("scope light 4");try send("grid off");try send("lang");try snapshot("aux-en")
        try check(!d.panel.grid && d.panel.english,"Switch state")
        try send("lang");try send("grid on");try send("scope light 3")
        try send("open! Matrix.csv");try send("plot heatmap *")
        d.key("right");d.key("right");try snapshot("aux-heatmap")
        try check(d.inspect==1 && d.beamTitle=="PROFILE","Heatmap row")
        try send("plot pca *")
        try check(abs(d.graph!.variance.reduce(0,+)-100)<0.00001 && d.auxiliary(.graph).bars.count==6,"Scree plot")
        try send("open! Readings.csv");try send("plot scatter A B")
        for _ in 0..<10 {d.key("right")}
        try send("scope cursor");try send("scope zoom 2");try snapshot("aux-cursor")
        guard let focus=d.auxiliary(.graph).focus,abs(focus.x-172)<0.001,abs(focus.y-172)<0.001 else {throw Issue("Crosshair centre")}
        try send("scope auto");try send("scope zoom 1");try send("fit linear")
        try snapshot("aux-residual")
        try check(d.beamTitle=="RESIDUAL" && d.auxiliary(.graph).dots.count==28,"Fitted residuals")
        try send("scope off")
        let off=withPanel(d.glass.printCRT(d.screen(),d.style),d.panel)
        try snapshot("aux-sleep")
        // Bitmap rows are measured downwards from the top of the export.
        let white=off.colorAt(x:2432,y:353)!.usingColorSpace(.sRGB)!
        try check(white.greenComponent>0.57 && abs(white.redComponent-white.greenComponent)<0.1,"Cold CRT glass")
        try send("scope power");try send("scope next");try send("scope prev")
        try check(d.panel.selector==0 && d.panel.brightness==3,"Rotary controls")
        let on=withPanel(d.glass.printCRT(d.screen(),d.style),d.panel)
        // A projected line can cross the exact centre. Compare the whole field.
        func luminance(_ frame:NSBitmapImageRep)->Double {
            var sum=0.0
            for x in -8...8 {
                for y in -8...8 {
                    let c=frame.colorAt(x:2432+x*18,y:353+y*18)!.usingColorSpace(.sRGB)!
                    sum+=0.2126*c.redComponent+0.7152*c.greenComponent+0.0722*c.blueComponent
                }
            }
            return sum/289
        }
        let unlit=luminance(off),lit=luminance(on)
        print("CRT off / lit",unlit,lit)
        try check(unlit>0.57 && lit<unlit-0.15,"Powered glass")
        guard let menu=NSApp.mainMenu?.items.compactMap({$0.submenu}).first(where:{$0.title=="Scope"}) else {throw Issue("Scope menu")}
        try check(menu.items.count==9,"All Scope menu commands")
        for item in menu.items {
            adjust(item)
            try check(!d.failure,"Menu "+item.title)
        }
        print("Scope menu",menu.items.count,d.panel.held,d.panel.brightness,d.panel.selector,d.panel.magnification,d.panel.grid)
        try check(d.panel.held && d.panel.brightness==1 && d.panel.selector==0 && d.panel.magnification==1 && !d.panel.grid,"Scope menu")
        print("PASS   Scope controls, lock, data, phosphor and power")
        try send("demo")
        try Data("\"Dose, mg\";Output\n1;2\n3;4\n".utf8).write(to:out.appendingPathComponent("quoted.csv"))
        try send("open! quoted.csv")
        try check(d.book?.table.names==["Dose, mg","Output"],"Quoted semicolon header")
        try send("glow color")
        try send("open Orbit/Coil.pdb")
        try check(d.film?.stop==0 && d.film?.tracks[0].sites.labels.count==6,"PDB")
        try snapshot("static")
        try send("open Orbit/Models.pdb")
        try check(d.film?.stop==11,"MODEL / ENDMDL")
        try send("open Orbit/A.xtc")
        try check(d.film?.tracks[0].sites.trace==false && d.film?.stop==400,"Raw XTC")
        try send("open Orbit/B.dcd")
        try check(d.film?.tracks[0].sites.trace==false && d.film?.stop==400,"Raw DCD")
        try snapshot("cloud")
        d.key("esc")
        try send("cd Orbit")
        try send("md Coil.pdb A.xtc B.dcd C.xtc")
        guard let movie=d.film else {throw Issue("Comparison did not open")}
        try check(movie.tracks.count==3 && movie.stop==400 && !d.panel.english && !d.palettes.contains(.color),"Three tracks")
        try check(movie.tracks.map{$0.samples[200].contacts}==[383,367,379],"Pair counts vs NumPy")
        try check(abs(movie.tracks[1].samples[200].rg-2.332683)<0.00001,"DCD Rg vs NumPy")
        try check(movie.tracks[0].ps[200]==20000 && movie.tracks[1].ps.isEmpty,"XTC time")
        d.insert(" ");d.key("right");d.insert("2")
        try check(!movie.playing && movie.frame==1 && movie.single==1,"Pause / step / solo")
        d.key("end");try check(movie.frame==400,"End")
        try send("frame 201")
        try send("spin off")
        try check(movie.frame==200 && !movie.spin,"Seek")
        try send("glow red")
        try snapshot("solo")
        d.insert("0")
        for mode in scopeModes {try send("scope "+mode);_ = d.screen()}
        try send("scope auto")
        try send("glow green")
        try snapshot("comparison")
        try send("metrics demo.csv")
        let data=try Table.read(d.url("demo.csv"))
        try check(data.rows.count==401 && data.rows[200][0]=="201" && data.rows[200][2]=="383","MD measures")
        try send("export console run.png")
        try check(fm.fileExists(atPath:d.url("run.png").path),"PNG export")
        d.key("esc")
        try check(d.film==nil && d.theme == .color && d.book?.table.names.first=="Dose, mg","Restore workspace")
        try send("open demo.csv")
        try send("plot line A C")
        try snapshot("md-line")
        try send("reel amber")
        try check(d.film?.synthetic==true && d.theme == .amber,"Reel")
        try send("frame 141")
        try snapshot("demo")
        print("PASS   PDB / models / raw XTC & DCD / three runs / metrics / six scope modes / export")
        print("PASS   "+d.glass.gpu.name)
    }
}

// Send events only to the verification window, without moving the system pointer.
private final class TestWheel:NSEvent {
    var position=NSPoint.zero
    var dy:CGFloat=1
    var precise=false
    override var locationInWindow:NSPoint {position}
    override var scrollingDeltaY:CGFloat {dy}
    override var hasPreciseScrollingDeltas:Bool {precise}
    override var momentumPhase:NSEvent.Phase {[]}
    override var phase:NSEvent.Phase {[]}
    override var timestamp:TimeInterval {10}
}
extension Application {
    func checkPanelInput() throws {
        let panel=desk.panel
        func point(_ x:CGFloat,_ y:CGFloat)->NSPoint {
            let scale=min(panel.bounds.width/470,panel.bounds.height/941)
            return panel.convert(NSPoint(x:panel.bounds.midX+scale*(x-235),y:panel.bounds.midY+scale*(y-470.5)),to:nil)
        }
        func expect(_ ok:Bool,_ name:String) throws {
            if !ok {throw Issue("Mouse: "+name+" "+desk.message)}
        }
        func mouse(_ kind:NSEvent.EventType,_ x:CGFloat,_ y:CGFloat) throws {
            let pos=point(x,y)
            if kind == .leftMouseDown {
                try expect(win.contentView!.hitTest(pos) === panel,"panel hit")
            }
            let event=NSEvent.mouseEvent(with:kind,location:pos,modifierFlags:[],timestamp:ProcessInfo.processInfo.systemUptime,windowNumber:win.windowNumber,context:nil,eventNumber:42,clickCount:1,pressure:1)!
            win.sendEvent(event)
        }
        func click(_ x:CGFloat,_ y:CGFloat) throws {
            try mouse(.leftMouseDown,x,y);try mouse(.leftMouseUp,x,y)
        }
        func drag(_ x:CGFloat,_ y:CGFloat,_ u:CGFloat,_ v:CGFloat) throws {
            try mouse(.leftMouseDown,x,y);try mouse(.leftMouseDragged,u,v);try mouse(.leftMouseUp,u,v)
        }
        let original=win.contentView!.bounds.size
        for size in [NSSize(width:780,height:480),NSSize(width:1350,height:600),original] {
            win.setContentSize(size);layout()
            try click(235,544);try expect(panel.selector==1,"click mode")
            try click(260,452);try expect(panel.selector==3,"select STAT by mark")
            try drag(235,544,130,544);try expect(panel.selector==0,"drag to AUTO")
            try click(137,585);try expect(panel.magnification==3,"zoom ×8")
            try drag(74,585,74,691);try expect(panel.magnification==0,"drag down")
            try click(333,585);try expect(panel.brightness==0,"switch off at dial")
            try drag(396,585,396,483);try expect(panel.brightness==3,"drag up")
            try drag(188,532,326,513);try expect(panel.selector==5,"arc to file")
            try click(140,519);try expect(panel.selector==0,"mode reset")
            try click(81,779);try expect(!panel.grid,"grid off")
            try click(81,695);try expect(panel.grid,"grid on by plate")
            try drag(235,799,235,747);try expect(panel.held,"hold")
            try click(265,544);try expect(panel.selector==0 && desk.failure,"hold blocks change")
            try click(235,779);try expect(!panel.held,"unlock")
            try click(389,778);try expect(panel.english,"language")
            try drag(389,757,389,802);try expect(!panel.english,"language reset")
            try click(235,210);try expect(!panel.held && panel.selector==0,"glass should be inert")
            let e=TestWheel()
            e.position=point(74,585);panel.scrollWheel(with:e)
            try expect(panel.magnification==1,"wheel step")
            e.precise=true;e.dy = -11;panel.scrollWheel(with:e)
            try expect(panel.magnification==1,"trackpad threshold")
            panel.scrollWheel(with:e);try expect(panel.magnification==0,"trackpad step")
            try expect(win.firstResponder===monitor,"command line focus")
        }
        print("PASS   Panel input at three window sizes");fflush(stdout)
    }
}
