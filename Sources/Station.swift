import AppKit
import MetalKit
final class Monitor: MTKView, NSTextInputClient {
    var displayedFrames=0
    let desk:Desk
    init(_ d:Desk) {
        desk=d
        super.init(frame:NSRect(x:0,y:0,width:944,height:708),device:d.glass.gpu)
        registerForDraggedTypes([.fileURL])
        framebufferOnly=false;isPaused=true;enableSetNeedsDisplay=false
        colorPixelFormat = .bgra8Unorm
        colorspace=CGColorSpace(name:CGColorSpace.sRGB)
    }
    required init(coder:NSCoder) {fatalError()}
    override var acceptsFirstResponder:Bool {true}
    override func draw(_ dirtyRect:NSRect) {
        if let src=desk.glass.input,let drawable=currentDrawable {
            displayedFrames+=1
            let age=ProcessInfo.processInfo.systemUptime-desk.sweep
            let sweep=desk.film == nil && desk.page == .graph && desk.choices.isEmpty && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            desk.glass.render(src,drawable.texture,desk.style,drawable,sweep ? Float(min(1,max(0,age/0.42))) : 1)
        }
    }
    func refresh() {
        desk.glass.input=desk.glass.texture(desk.screen())
        draw()
    }
    func openURLs(_ files:[URL]) {
        guard !files.isEmpty,!desk.editing,desk.confirm==nil else {return}
        let paths=files.map{shellPath($0.path)}
        desk.submit((files.count==1 ? "open ":"md ")+paths.joined(separator:" "))
        refresh()
    }
    override func draggingEntered(_ sender:NSDraggingInfo)->NSDragOperation { .copy }
    override func performDragOperation(_ sender:NSDraggingInfo)->Bool {
        guard let files=sender.draggingPasteboard.readObjects(forClasses:[NSURL.self],options:[.urlReadingFileURLsOnly:true]) as? [URL],!files.isEmpty else {return false}
        openURLs(files);return true
    }
    override func mouseDragged(with event:NSEvent) {
        guard let t=desk.film else {return}
        t.yaw+=event.deltaX*0.01;t.pitch+=event.deltaY*0.01;refresh()
    }
    override func keyDown(with e:NSEvent) {
        NSCursor.setHiddenUntilMouseMoves(true)
        let key=e.charactersIgnoringModifiers?.lowercased() ?? ""
        let ctrl=e.modifierFlags.contains(.control)
        if hasMarkedText() {interpretKeyEvents([e]);return}
        // Match the letter, not the function row. Leave Ctrl+Cmd+F to macOS.
        if e.modifierFlags.intersection([.control,.command,.option,.shift]) == .control,
           key=="f" || key=="g" {
            if !e.isARepeat {
                desk.function(key=="f" ? 3:7)
                refresh()
            }
            return
        }
        if !desk.choices.isEmpty,Int(key) != nil {desk.key(key);refresh();return}
        if let f=[122:1,120:2,99:3,118:4,96:5,97:6,98:7,100:8,101:9,109:10][Int(e.keyCode)] {
            desk.function(f)
        } else if ctrl,let k=["e":"edit","p":"prev","n":"next","u":"clear","a":"home","c":"esc"][key] {
            desk.key(k)
        } else if let k=[36:"return",76:"return",51:"delete",117:"forward",53:"esc",48:"tab",123:"left",124:"right",125:"down",126:"up",116:"pgup",121:"pgdown",115:"home",119:"end"][Int(e.keyCode)] {
            desk.key(k)
        } else {interpretKeyEvents([e]);return}
        refresh()
    }
    func attributedSubstring(forProposedRange range:NSRange,actualRange: NSRangePointer?) -> NSAttributedString? {nil}
    func validAttributesForMarkedText()->[NSAttributedString.Key] {[]}
    func characterIndex(for point:NSPoint)->Int {NSNotFound}
    func firstRect(forCharacterRange range:NSRange,actualRange:NSRangePointer?)->NSRect {
        let x=0.14+0.01465*Double(min(50,cells(String(desk.cmd.prefix(desk.caret)))))
        let r=NSRect(x:x*bounds.width,y:(isFlipped ? 0.79:0.18)*bounds.height,width:10,height:24)
        return window?.convertToScreen(convert(r,to:nil)) ?? .zero
    }
    func hasMarkedText()->Bool {!desk.marked.isEmpty}
    func markedRange()->NSRange {NSRange(location:hasMarkedText() ? 0:NSNotFound,length:desk.marked.utf16.count)}
    func selectedRange()->NSRange {NSRange(location:String(desk.cmd.prefix(desk.caret)).utf16.count,length:0)}
    func unmarkText() {desk.marked="";refresh()}
    func setMarkedText(_ string:Any,selectedRange:NSRange,replacementRange:NSRange) {
        desk.marked=(string as? NSAttributedString)?.string ?? string as? String ?? "";refresh()
    }
    func insertText(_ string:Any,replacementRange:NSRange) {
        desk.marked=""
        desk.insert((string as? NSAttributedString)?.string ?? string as? String ?? "");refresh()
    }
}

final class Application:NSObject,NSApplicationDelegate,NSWindowDelegate {
    var monitor:Monitor!,win:NSWindow!,desk:Desk!,timer:Timer!
    let record=CommandLine.arguments.firstIndex(of:"--record-demo")
    let verify=CommandLine.arguments.contains("--verify") || CommandLine.arguments.contains("--record-demo")
    var root:URL!
    func applicationDidFinishLaunching(_ notification:Notification) {
        do {
            let font=Bundle.main.resourceURL!.appendingPathComponent("fonts/GlowMonoSC-Bold.ttf")
            CTFontManagerRegisterFontsForURL(font as CFURL,.process,nil)
            guard NSFont(name:"GlowMonoSC-Bold",size:24) != nil else {throw Issue("Glow font unavailable")}
            let fm=FileManager.default
            root=verify ? URL(fileURLWithPath:fm.currentDirectoryPath).appendingPathComponent("build.noindex/check-"+UUID().uuidString,isDirectory:true) :
                fm.homeDirectoryForCurrentUser.appendingPathComponent("GlowPlot",isDirectory:true)
            try fm.createDirectory(at:root,withIntermediateDirectories:true)
            let samples=Bundle.main.resourceURL!.appendingPathComponent("Examples",isDirectory:true)
            for u in try fm.contentsOfDirectory(at:samples,includingPropertiesForKeys:nil) {
                let to=root.appendingPathComponent(u.lastPathComponent)
                if !fm.fileExists(atPath:to.path) {try fm.copyItem(at:u,to:to)}
            }
            let panel=PanelControls(frame:.zero)
            panel.adjust={ [weak self] op,arg in self?.adjustControl(op,arg) }
            desk=try Desk(Glass(),panel,root,test:verify)
            monitor=Monitor(desk)
            let size=NSScreen.main?.visibleFrame.size ?? CGSize(width:1440,height:900)
            let h=verify ? 708.0:floor(min(834,size.height-46,size.width/1.86))
            win=NSWindow(contentRect:NSRect(x:0,y:0,width:round(h*11/6),height:h),styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
            win.delegate=self;win.isReleasedWhenClosed=false;win.title="GlowPlot";win.titleVisibility = .hidden
            win.appearance=NSAppearance(named:.darkAqua);win.backgroundColor = .black
            win.contentMinSize=NSSize(width:780,height:480);win.tabbingMode = .disallowed
            win.contentView!.addSubview(monitor);win.contentView!.addSubview(panel)
            win.center()
            desk.redraw={ [weak self] in self?.monitor.refresh() }
            desk.togglePanel={ [weak self] in self?.desk.panel.isHidden.toggle();self?.layout() }
            desk.close={ [weak self] in self?.win.performClose(nil) }
            setupMenu()
            layout()
            win.makeFirstResponder(monitor)
            if verify {win.ignoresMouseEvents=true;win.orderBack(nil)}
            else {win.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)}
            if !verify {
                let args=CommandLine.arguments
                if let pos=args.firstIndex(of:"--reel") {
                    desk.submit("reel "+(args.dropFirst(pos+1).first ?? "amber"))
                } else if let pos=args.firstIndex(of:"--md") {
                    let files=args.dropFirst(pos+1).map{shellPath(URL(fileURLWithPath:$0).path)}
                    desk.submit("md "+files.joined(separator:" "))
                }
            }
            monitor.refresh()
            timer=Timer.scheduledTimer(withTimeInterval:1.0/25,repeats:true){[weak self] _ in
                guard let s=self,s.win.occlusionState.contains(.visible) else {return}
                s.desk.panel.tick()
                if let t=s.desk.film,t.advance(ProcessInfo.processInfo.systemUptime) {s.monitor.refresh()}
                else if s.win.isKeyWindow {s.monitor.draw()}
            }
            if verify {
                DispatchQueue.main.asyncAfter(deadline:.now()+0.3) {
                    do {
                        if let k=self.record {
                            guard k+1<CommandLine.arguments.count else {throw Issue("Supply a new .mp4 path")}
                            print("OUTPUT "+self.root.path);fflush(stdout)
                            try self.recordDemo(URL(fileURLWithPath:CommandLine.arguments[k+1]))
                        } else {try self.runChecks()}
                        exit(0)
                    }
                    catch {fputs("FAIL: \(error)\n",stderr);exit(1)}
                }
            }
        } catch {
            if verify { fputs("Startup: \(error)\n",stderr);exit(1) }
            NSAlert(error:error).runModal();NSApp.terminate(nil)
        }
    }
    func layout() {
        let size=win.contentView!.bounds.size
        let pw=round(min(size.height*470/941,size.width*0.34))
        let width=size.width-(desk.panel.isHidden ? 0:pw)
        let h=min(size.height,width*0.75)
        let w=min(width,h*4/3)
        let left=round((width-w)/2)
        monitor.frame=NSRect(x:left,y:round((size.height-h)/2),width:round(w),height:round(h))
        desk.panel.frame=NSRect(x:left+round(w),y:round((size.height-h)/2),width:pw,height:round(h))
    }
    func windowDidResize(_ n:Notification) {layout()}
    func windowDidBecomeKey(_ n:Notification) {monitor?.draw()}
    func windowShouldClose(_ sender:NSWindow)->Bool {
        if !desk.dirty {return true}
        let a=NSAlert();a.messageText="保存工作站工程？"
        a.informativeText="工程包含数据副本、选列、图表参数与配色。"
        a.addButton(withTitle:"保存");a.addButton(withTitle:"取消");a.addButton(withTitle:"放弃修改")
        let result=a.runModal()
        if result == .alertThirdButtonReturn {return true}
        if result == .alertFirstButtonReturn {desk.endMD();saveAs();return !desk.dirty}
        return false
    }
    func windowWillClose(_ n:Notification) {desk.dirty=false;timer?.invalidate()}
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {true}
    func applicationShouldTerminate(_ sender:NSApplication)->NSApplication.TerminateReply {
        desk == nil || !desk.dirty || windowShouldClose(win) ? .terminateNow:.terminateCancel
    }
    func setupMenu() {
        let bar=NSMenu();NSApp.mainMenu=bar
        func group(_ title:String)->NSMenu {
            let item=NSMenuItem();bar.addItem(item);let m=NSMenu(title:title);item.submenu=m;return m
        }
        func add(_ m:NSMenu,_ name:String,_ key:String,_ action:Selector,_ target:AnyObject?=nil) {
            let item=m.addItem(withTitle:name,action:action,keyEquivalent:key);item.target=target
        }
        let app=group("GlowPlot")
        add(app,"Hide GlowPlot","h",#selector(NSApplication.hide(_:)))
        add(app,"Quit GlowPlot","q",#selector(NSApplication.terminate(_:)))
        let file=group("File")
        add(file,"Open data, structure or trajectories…","o",#selector(openFile),self)
        add(file,"Save Project or Measurements As…","s",#selector(saveAs),self)
        add(file,"Close","w",#selector(NSWindow.performClose(_:)))
        let edit=group("Edit")
        add(edit,"Undo","z",#selector(undo),self);add(edit,"Redo","Z",#selector(redo),self)
        add(edit,"Paste","v",#selector(pasteText),self);add(edit,"Copy","c",#selector(copyText),self)
        let view=group("Station")
        for (i,t) in ["Help","Worksheet","Plot","Statistics","Linear fit","Figure settings","Phosphor","Glass","Export PNG","Files"].enumerated() {
            let item=view.addItem(withTitle:t,action:#selector(shortcut(_:)),keyEquivalent:String((i+1)%10))
            item.target=self;item.tag=i+1
        }
        let aux=group("Scope")
        for (name,key,cmd) in [("Power","d","power"),("Previous mode","[","prev"),("Next mode","]","next"),("Zoom out","-","out"),("Zoom in","=","in"),("Dim",";","dimmer"),("Brighten","'","brighter"),("Hold / Live","k","hold"),("Plot grid","g","grid")] {
            let item=aux.addItem(withTitle:name,action:#selector(adjust(_:)),keyEquivalent:key)
            item.target=self;item.representedObject=cmd
        }
        add(view,"Molecular playback","p",#selector(playDemo),self)
        add(view,"Toggle instruments","i",#selector(toggle),self)
        add(view,"Switch plate language","l",#selector(language),self)
        add(view,"Cycle phosphor","b",#selector(mono),self)
        add(view,"Mute","M",#selector(mute),self)
        let f=view.addItem(withTitle:"Full Screen",action:#selector(NSWindow.toggleFullScreen(_:)),keyEquivalent:"f")
        f.keyEquivalentModifierMask=[.command,.control]
    }
    @objc func adjust(_ sender:NSMenuItem){
        guard let op=sender.representedObject as? String else {return}
        adjustControl(op,"")
    }
    func adjustControl(_ op:String,_ arg:String) {
        guard desk.confirm==nil else {return}
        desk.attempt {
            if op=="grid" || op=="lang" {try desk.execute(op)}
            else {try desk.scopeCommand(op,arg)}
        }
        monitor.refresh()
    }
    @objc func shortcut(_ sender:NSMenuItem){desk.function(sender.tag);monitor.refresh()}
    @objc func playDemo(){if !desk.editing && desk.confirm==nil {desk.submit("reel");monitor.refresh()}}
    @objc func toggle(){desk.togglePanel();monitor.refresh()}
    @objc func language(){desk.panel.toggle(1)}
    @objc func mono(){desk.cycleMono();monitor.refresh()}
    @objc func mute(){desk.panel.toggle(2);desk.film?.syncSound(desk.panel.muted)}
    @objc func undo(){desk.submit("undo");monitor.refresh()}
    @objc func redo(){desk.submit("redo");monitor.refresh()}
    @objc func pasteText(){if let str=NSPasteboard.general.string(forType:.string){desk.insert(str);monitor.refresh()}}
    @objc func copyText(){
        var str=desk.cmd
        if str.isEmpty && desk.page == .sheet {str=desk.book?.table.rows[desk.row][desk.col] ?? ""}
        if str.isEmpty && desk.page == .report {str=desk.report.joined(separator:"\n")}
        if str.isEmpty {str=desk.folder.path}
        NSPasteboard.general.clearContents();NSPasteboard.general.setString(str,forType:.string)
    }
    @objc func openFile(){
        let p=NSOpenPanel();p.directoryURL=desk.folder
        p.allowsMultipleSelection=true
        p.message="Select one data file, or a PDB and up to three XTC / DCD runs."
        if p.runModal() == .OK {monitor.openURLs(p.urls)}
        win.makeFirstResponder(monitor)
    }
    @objc func saveAs(){
        if desk.film != nil {
            let p=NSSavePanel();p.directoryURL=desk.folder
            p.nameFieldStringValue="measurements.csv"
            if p.runModal() == .OK,let u=p.url {
                let path=u.pathExtension.lowercased()=="csv" ? u:u.appendingPathExtension("csv")
                desk.submit((path==u ? "metrics! ":"metrics ")+shellPath(path.path));monitor.refresh()
            }
            win.makeFirstResponder(monitor);return
        }
        guard let b=desk.book else {return}
        let p=NSSavePanel();p.directoryURL=desk.folder
        p.nameFieldStringValue=(b.name as NSString).deletingPathExtension+".glow"
        if p.runModal() == .OK,let u=p.url {
            let path=u.pathExtension.lowercased()=="glow" ? u : u.appendingPathExtension("glow")
            desk.submit((path==u ? "save! ":"save ")+shellPath(path.path));monitor.refresh()
        }
        win.makeFirstResponder(monitor)
    }
}
