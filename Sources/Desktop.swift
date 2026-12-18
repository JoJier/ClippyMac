import AppKit
import SwiftUI

final class PetSurface:NSView {
    var frameImage:CGImage? {didSet{needsDisplay=true}}
    var onTap:(()->Void)?
    var onDouble:(()->Void)?
    var menuForPet:(()->NSMenu)?
    var moved:((Bool)->Void)?
    var origin=NSPoint.zero
    var start=NSPoint.zero
    var dragging=false
    var clickTask:DispatchWorkItem?
    var pointerDown=false
    override var isOpaque:Bool {false}
    override func acceptsFirstMouse(for event:NSEvent?)->Bool{true}
    override func draw(_ dirtyRect:NSRect){
        guard let c=NSGraphicsContext.current?.cgContext else{return}
        c.clear(bounds)
        guard let img=frameImage else{return}
        c.interpolationQuality = .none
        c.draw(img,in:bounds)
    }
    override func mouseDown(with event:NSEvent){
        clickTask?.cancel()
        if event.modifierFlags.contains(.control){rightMouseDown(with:event);return}
        pointerDown=true
        origin=window!.frame.origin;start=window!.convertPoint(toScreen:event.locationInWindow);dragging=false
    }
    override func mouseDragged(with event:NSEvent){
        guard let panel=window else {return}
        let pt=panel.convertPoint(toScreen:event.locationInWindow)
        if !dragging && hypot(pt.x-start.x,pt.y-start.y) < 3 {return}
        dragging=true
        window?.setFrameOrigin(NSPoint(x:origin.x+pt.x-start.x,y:origin.y+pt.y-start.y))
        moved?(false)
    }
    override func mouseUp(with event:NSEvent){
        guard pointerDown else {return}
        pointerDown=false
        // Mouse events from a trackpad or another input device can coalesce.
        if !dragging,let w=window {
            let pt=w.convertPoint(toScreen:event.locationInWindow)
            if hypot(pt.x-start.x,pt.y-start.y)>=4 {mouseDragged(with:event)}
        }
        if dragging {dragging=false;moved?(true);return}
        if event.clickCount>=2 {clickTask?.cancel();onDouble?();return}
        let t=DispatchWorkItem{[weak self] in self?.onTap?()}; clickTask=t
        DispatchQueue.main.asyncAfter(deadline:.now()+0.22,execute:t)
    }
    override func rightMouseDown(with event:NSEvent){
        if let menu=menuForPet?(){NSMenu.popUpContextMenu(menu,with:event,for:self)}
    }
    override func resetCursorRects(){addCursorRect(bounds,cursor:.openHand)}
}
// The pet is a passive NSPanel. The chat needs its own activating window,
// otherwise a caret can be visible while another application receives input.
final class ChatWindow:NSWindow {
    var closePanel:(()->Void)?
    override var canBecomeKey:Bool{true}
    override var canBecomeMain:Bool{true}
    weak var editor:MessageEditor?
    var focusPending=false
    func requestEditing() {
        focusPending=true
        focusIfReady()
    }
    func focusIfReady() {
        guard focusPending, isVisible, NSApp.isActive, isKeyWindow,
              let field=editor, field.window===self else{return}
        if firstResponder === field || makeFirstResponder(field) {focusPending=false}
    }
    func presentForInput(_ editing:Bool) {
        focusPending=editing
        makeKeyAndOrderFront(nil)
        if !NSApp.isActive { NSApp.activate() }
        focusIfReady()
    }
    override func becomeKey() {
        super.becomeKey()
        focusIfReady()
    }
    override func resignKey() {
        focusPending=false
        super.resignKey()
    }
    override func cancelOperation(_ sender:Any?){closePanel?()}
    override func sendEvent(_ event:NSEvent){
        if event.type == .leftMouseDown {
            if !NSApp.isActive {NSApp.activate()}
            if !isKeyWindow {makeKey()}
        }
        if event.type == .keyDown && event.keyCode == 53 {
            if let t=firstResponder as? NSTextView, t.hasMarkedText(){super.sendEvent(event);return}
            closePanel?();return
        }
        super.sendEvent(event)
    }
    override func performKeyEquivalent(with event:NSEvent)->Bool {
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
            switch event.charactersIgnoringModifiers {
            case "w":closePanel?();return true
            case "q":NSApp.terminate(nil);return true
            case "v":return NSApp.sendAction(#selector(NSText.paste(_:)),to:nil,from:self)
            case "a":return NSApp.sendAction(#selector(NSText.selectAll(_:)),to:nil,from:self)
            case "x":return NSApp.sendAction(#selector(NSText.cut(_:)),to:nil,from:self)
            case "c":return NSApp.sendAction(#selector(NSText.copy(_:)),to:nil,from:self)
            case "z":if let u=firstResponder?.undoManager {u.undo();return true}
            default:break
            }
        }
        return super.performKeyEquivalent(with:event)
    }
}
func clamp(_ num:CGFloat,_ minV:CGFloat,_ maxV:CGFloat)->CGFloat {max(minV,min(maxV,num))}
func layoutBubble(_ f:NSRect,_ visible:NSRect)->(NSRect,Bool,CGFloat){
    let above=f.maxY+panelHeight+pointSize<=visible.maxY-4
    let below=f.minY-panelHeight-pointSize>=visible.minY+4
    let top=(!above && (below || f.midY>visible.midY))
    let focus=f.minX+f.width*0.45
    let x=clamp(focus-panelWidth*0.63,visible.minX+4,visible.maxX-panelWidth-4)
    let y0=top ? f.minY-panelHeight-pointSize+6 : f.maxY-5
    let y=clamp(y0,visible.minY+3,visible.maxY-panelHeight-pointSize-3)
    return (NSRect(x:x.rounded(),y:y.rounded(),width:panelWidth,height:panelHeight+pointSize),top,(focus-x-8).rounded())
}
final class Desk:NSObject,NSApplicationDelegate,NSMenuDelegate {
    let m=Conversation(history:.local,offline:LocalModel.discover())
    let player=Projector()
    let defaults=UserDefaults.standard
    var status:NSStatusItem!
    var surface:PetSurface!
    var pet:NSPanel!
    var pop:ChatWindow!
    var clock:Timer?
    var lastMouse=NSPoint.zero
    var lastTouch:TimeInterval=0
    var lastLook:TimeInterval=0
    var lastType:TimeInterval=0
    var idleDue:TimeInterval=0
    var nextNap:TimeInterval=0
    var lastAction=""
    var activeDemo=false
    var exiting=false
    var hidden=false
    var quiet=false
    var follow=true
    var showSize=1.5
    var now:TimeInterval {ProcessInfo.processInfo.systemUptime}
    var desk:NSRect {pet?.screen?.visibleFrame ?? NSScreen.main?.visibleFrame ?? NSRect(x:0,y:0,width:1440,height:900)}
    var size:NSSize {NSSize(width:124*showSize,height:(93*showSize).rounded())}

    func configure(_ p:NSWindow){
        p.isOpaque=false;p.backgroundColor = .clear;p.hidesOnDeactivate=false
        p.level = .floating;p.isReleasedWhenClosed=false;p.animationBehavior = .none
        p.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
        p.isMovableByWindowBackground=false
    }
    func applicationDidFinishLaunching(_ notification:Notification) {
        if let identifier=Bundle.main.bundleIdentifier,
           let app=NSRunningApplication.runningApplications(withBundleIdentifier:identifier).first(where:{$0.processIdentifier != ProcessInfo.processInfo.processIdentifier}) {
            app.activate(options:[]);NSApp.terminate(nil);return
        }
        defaults.register(defaults:["sound":true,"follow":true,"scale":1.5,"quiet":false])
        quiet=defaults.bool(forKey:"quiet");follow=defaults.bool(forKey:"follow")
        showSize=clamp(defaults.double(forKey:"scale"),1,2.5)
        m.effects=defaults.bool(forKey:"sound");player.soundOn=m.effects
        let pos=NSRect(origin:.zero,size:size)
        pet=NSPanel(contentRect:pos,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        pet.title="小夹";configure(pet);pet.hasShadow=false
        surface=PetSurface(frame:pos);pet.contentView=surface
        surface.setAccessibilityElement(true);surface.setAccessibilityRole(.button)
        surface.setAccessibilityLabel("小夹，点一下聊天，双击表演，按住拖动")
        surface.onTap={ [weak self] in self?.tap() }
        surface.onDouble={ [weak self] in self?.performAct(featured.randomElement()!) }
        surface.menuForPet={ [weak self] in self?.menu() ?? NSMenu() }
        surface.moved={ [weak self] done in self?.move(done) }
        if let old=defaults.string(forKey:"origin"){
            pet.setFrameOrigin(NSPointFromString(old));keepOnScreen()
        }else{resetCorner()}
        pop=ChatWindow(contentRect:NSRect(x:0,y:0,width:panelWidth,height:panelHeight+pointSize),styleMask:[.borderless],backing:.buffered,defer:false)
        pop.title="小夹的对话 · 1.2";configure(pop);pop.hasShadow=true
        pop.closePanel={ [weak self] in self?.closeBalloon() }
        let host=NSHostingView(rootView:Balloon(m:m));host.sizingOptions=[]
        pop.contentView=host
        pop.setContentSize(NSSize(width:panelWidth,height:panelHeight+pointSize))
        m.play={ [weak self] key in
            guard let self=self else{return}
            if self.m.busy && key=="Thinking" {self.activeDemo=false;self.player.play(key,limit:81000)}
            else {self.performAct(key)}
        }
        m.typing={ [weak self] in self?.didType() }
        m.toggleAudio={ [weak self] in self?.toggleAudio() }
        m.hide={ [weak self] in self?.closeBalloon() }
        m.endWork={ [weak self] key in
            guard let self=self,!self.hidden,!self.exiting else{return}
            self.touch()
            if self.player.current=="Thinking"{
                self.player.windDown{[weak self] in self?.response(key)}
            } else if !self.activeDemo {self.response(key)}
        }
        player.show={ [weak self] img in self?.surface.frameImage=img }
        player.changed={ [weak self] a in self?.m.playing=a }
        status=NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)
        status.button?.image=NSImage(systemSymbolName:"paperclip",accessibilityDescription:"小夹")
        status.button?.toolTip="小夹 · Clippy";status.menu=menu()
        Archive.shared.prepareSounds()
        pet.orderFrontRegardless()
        lastMouse=NSEvent.mouseLocation; touch()
        player.play("Greeting",manual:true,silent:true)
        let first = !defaults.bool(forKey:"hasRun")
        if first {
            defaults.set(true,forKey:"hasRun")
            let mark=lastTouch
            DispatchQueue.main.asyncAfter(deadline:.now()+3.65){[weak self] in
                guard let self=self,!self.hidden,self.lastTouch==mark else{return}
                self.showBalloon(.talk,activate:false)
                DispatchQueue.main.asyncAfter(deadline:.now()+26){[weak self] in
                    guard let self=self,!self.pop.isKeyWindow,self.lastTouch==mark,self.m.page == .talk,self.m.messages.isEmpty else{return}
                    self.closeBalloon()
                }
            }
        }
        clock=Timer.scheduledTimer(withTimeInterval:0.18,repeats:true){[weak self] _ in self?.tick()}
        clock?.tolerance=0.035
    }
    func response(_ key:String){if key=="RestPose" {player.stop()} else {player.play(key,silent:true)}}
    func touch(){
        lastTouch=now;idleDue=now+Double.random(in:4.0...7.5);nextNap=now+90
    }
    func didType(){
        touch();lastType=now
        guard !m.busy,!activeDemo,!quiet,player.current != "Writing" else{return}
        player.play("Writing",limit:55000,silent:true)
    }
    func tick(){
        if hidden || surface.dragging || exiting {return}
        if player.current=="Writing" && !activeDemo && now-lastType>1.15 {player.windDown()}
        guard player.current.isEmpty,!quiet,!m.busy else{return}
        let mouse=NSEvent.mouseLocation
        let dx=mouse.x-(pet.frame.minX+pet.frame.width*0.45)
        let dy=mouse.y-(pet.frame.minY+pet.frame.height*0.66)
        let dist=hypot(dx,dy)
        if follow && dist<480 && dist>21 && now-lastLook>2.3 &&
            hypot(mouse.x-lastMouse.x,mouse.y-lastMouse.y)>35 {
            lastMouse=mouse;lastLook=now;idleDue=now+4;nextNap=now+90
            player.play(gaze(dx,dy),manual:false,silent:true);return
        }
        guard now>idleDue else{return}
        if now>nextNap && !pop.isVisible {
            player.play("IdleSnooze",manual:false,limit:25000,silent:true)
            nextNap=now+90;idleDue=now+22;return
        }
        let list = ["Idle1_1","IdleEyeBrowRaise","IdleSideToSide","Idle1_1","IdleHeadScratch","IdleFingerTap","Idle1_1"]
        let unusual = ["IdleAtom","IdleRopePile","IdleHeadScratch","IdleSnooze","Alert"]
        let special=now-lastTouch>30 && !pop.isVisible && Int.random(in:1...7)==1
        let k=(special ? unusual:list).filter{$0 != lastAction}.randomElement()!
        player.play(k,manual:false,silent:true);lastAction=k;idleDue=now+Double.random(in:6...13)
    }
    func tap(){
        guard !exiting else{return}
        touch()
        if hidden {showPet()}
        if pop.isVisible {closeBalloon()}
        else {
            if !activeDemo && !m.busy {player.play("IdleEyeBrowRaise",silent:true)}
            showBalloon(.talk)
        }
    }
    func align(){
        let layout=layoutBubble(pet.frame,desk)
        if m.topTail != layout.1 {m.topTail=layout.1}
        if m.tailX != layout.2 {m.tailX=layout.2}
        pop.setFrame(layout.0,display:true,animate:false)
    }
    func showBalloon(_ page:Page,activate:Bool=true) {
        if hidden {showPet()}
        m.page=page;align()
        if activate {pop.presentForInput(page == .talk)}
        else {pop.orderFrontRegardless()}
    }
    func applicationDidBecomeActive(_ notification:Notification) {
        guard let pop=pop,pop.isVisible,pop.focusPending else{return}
        if !pop.isKeyWindow { pop.makeKey() }
        pop.focusIfReady()
    }
    func closeBalloon(){
        pop.focusPending=false
        pop.orderOut(nil)
        if player.current=="Writing" && !activeDemo {player.windDown()}
    }
    func move(_ done:Bool) {
        touch()
        if done {keepOnScreen();defaults.set(NSStringFromPoint(pet.frame.origin),forKey:"origin")}
        if pop.isVisible {align()}
    }
    func keepOnScreen() {
        let f=pet.frame
        let screen=NSScreen.screens.max{a,b in
            let p=f.intersection(a.visibleFrame), q=f.intersection(b.visibleFrame)
            return p.width*p.height < q.width*q.height
        }
        let r=screen?.visibleFrame ?? desk
        if !f.intersects(r){resetCorner();return}
        let x=clamp(f.minX,r.minX,r.maxX-f.width),y=clamp(f.minY,r.minY,r.maxY-f.height)
        pet.setFrameOrigin(NSPoint(x:x.rounded(),y:y.rounded()))
    }
    func resetCorner(){
        let r=NSScreen.main?.visibleFrame ?? desk
        pet.setFrameOrigin(NSPoint(x:r.maxX-size.width-24,y:r.minY+28))
    }
    func applicationDidChangeScreenParameters(_ notification:Notification){
        if pet != nil && pop != nil {move(true)}
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool{
        if pet != nil {if hidden{showPet()};showBalloon(.talk)}
        return true
    }
    func performAct(_ key:String){
        if hidden {showPet()}
        if exiting {return}
        touch(); activeDemo=true
        let finish={ [weak self] in
            guard let self=self else{return}
            self.activeDemo=false;self.player.stop();self.idleDue=self.now+4
            if self.m.busy {self.player.play("Thinking",limit:80000,silent:true)}
        }
        if key=="Hide" || key=="GoodBye" {
            player.play(key){[weak self] in self?.player.play("Show",silent:true,after:finish)}
        } else { player.play(key,after:finish) }
    }
    func toggleAudio(){
        m.effects.toggle();player.soundOn=m.effects;defaults.set(m.effects,forKey:"sound")
        if !m.effects {Archive.shared.mute()}
    }
    func showPet(){
        hidden=false;activeDemo=false;pet.orderFrontRegardless();touch();player.play("Show",silent:true)
    }
    func hidePet() {
        closeBalloon();hidden=true;activeDemo=false
        player.play("Hide",silent:true){[weak self] in self?.pet.orderOut(nil)}
    }
    func menu()->NSMenu {
        let menu=NSMenu();menu.delegate=self;populate(menu);return menu
    }
    func menuNeedsUpdate(_ menu:NSMenu){populate(menu)}
    func populate(_ menu:NSMenu){
        menu.removeAllItems()
        func item(_ title:String,_ cmd:String,checked:Bool=false,to target:NSMenu?=nil){
            let i=NSMenuItem(title:title,action:#selector(dispatch(_:)),keyEquivalent:"")
            i.target=self;i.representedObject=cmd;i.state=checked ? .on:.off
            (target ?? menu).addItem(i)
        }
        let label=NSMenuItem(title:"小夹  ·  Clippy",action:nil,keyEquivalent:"");label.isEnabled=false;menu.addItem(label)
        item("和小夹聊天","talk");item("聊天记录…","history");item("动作集…","gallery");item("随机表演","random")
        let quick=NSMenuItem(title:"经典动画",action:nil,keyEquivalent:"");let sm=NSMenu()
        for key in featured {item(titleFor(key),key,to:sm)}
        quick.submenu=sm;menu.addItem(quick)
        menu.addItem(.separator())
        item("动作音效","sound",checked:m.effects)
        item("视线跟随鼠标","look",checked:follow)
        item("暂停自动动作","quiet",checked:quiet)
        let scale=NSMenuItem(title:"大小",action:nil,keyEquivalent:"");let sizes=NSMenu()
        for (n,t) in [(1.0,"原始尺寸 · 100%"),(1.5,"适中 · 150%"),(2.0,"大 · 200%"),(2.5,"特大 · 250%")] {
            item(t,"size\(n)",checked:n==showSize,to:sizes)
        }
        scale.submenu=sizes;menu.addItem(scale)
        item("移回右下角","reset");item(hidden ? "显示小夹":"暂时隐藏","toggle")
        menu.addItem(.separator());item("退出小夹","quit")
    }
    @objc func dispatch(_ sender:NSMenuItem){
        guard let cmd=sender.representedObject as? String,!exiting else{return}
        touch()
        switch cmd {
        case "talk":showBalloon(.talk)
        case "history":showBalloon(.history)
        case "gallery":showBalloon(.theater)
        case "random":performAct(featured.randomElement()!)
        case "sound":toggleAudio()
        case "look":follow.toggle();defaults.set(follow,forKey:"follow")
        case "quiet":quiet.toggle();defaults.set(quiet,forKey:"quiet");if quiet && !activeDemo && !m.busy{player.stop()}
        case "toggle":if hidden {showPet()} else {hidePet()}
        case "reset":if hidden {showPet()};resetCorner();move(true)
        case "quit":
            exiting=true;closeBalloon();m.stop()
            if hidden {NSApp.terminate(nil)}
            else {player.play("GoodBye",manual:false){NSApp.terminate(nil)}}
        default:
            if cmd.hasPrefix("size"),let s=Double(cmd.dropFirst(4)){
                showSize=s;defaults.set(s,forKey:"scale")
                let new=NSRect(x:pet.frame.midX-size.width/2,y:pet.frame.minY,width:size.width,height:size.height)
                pet.setFrame(new,display:true);move(true)
            }else{performAct(cmd)}
        }
    }
    func applicationWillTerminate(_ notification:Notification){exiting=true;m.stop();Archive.shared.mute()}
}
