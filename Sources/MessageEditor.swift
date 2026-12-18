import AppKit
import SwiftUI

// Let the input method consume candidate-selection keys before deciding
// whether a Return is a chat submission. Never intercept other apps' events.
final class MessageEditor: NSTextView {
    weak var model: Conversation?
    var focusChanged: ((Bool) -> Void)?
    var viewHeight: ((CGFloat) -> Void)?
    var lastHeight: CGFloat = 0
    var requested = -1
    var syncing = false
    private let draftUndo = UndoManager()
    override var undoManager: UndoManager? { draftUndo }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let chat = window as? ChatWindow else {return}
        chat.editor = self
        chat.initialFirstResponder = self
        DispatchQueue.main.async { [weak self, weak chat] in
            guard let self, let chat, chat.editor === self, chat.isKeyWindow else {return}
            chat.requestEditing()
        }
    }
    override func viewWillMove(toWindow newWindow: NSWindow?) {
        if let chat = window as? ChatWindow, chat.editor === self, newWindow !== chat {
            chat.editor = nil
            chat.initialFirstResponder = nil
        }
        super.viewWillMove(toWindow:newWindow)
    }
    override func mouseDown(with event:NSEvent) {
        if let chat = window as? ChatWindow {
            if !NSApp.isActive { NSApp.activate() }
            if !chat.isKeyWindow { chat.makeKey() }
            chat.requestEditing()
        }
        super.mouseDown(with:event)
    }
    override func becomeFirstResponder() -> Bool {
        let ok = super.becomeFirstResponder()
        if ok {focusChanged?(true)}
        return ok
    }
    override func resignFirstResponder() -> Bool {
        let ok = super.resignFirstResponder()
        if ok {focusChanged?(false)}
        return ok
    }
    override func doCommand(by selector:Selector) {
        if selector == #selector(NSResponder.insertNewline(_:)), !hasMarkedText() {
            if NSApp?.currentEvent?.modifierFlags.contains(.shift) == true {
                insertNewlineIgnoringFieldEditor(nil)
            } else if let model, !model.busy {
                model.text=string
                model.send()
            }
            return
        }
        super.doCommand(by:selector)
    }
    override func didChangeText() {
        super.didChangeText()
        guard !syncing else{return}
        if model?.text != string {model?.text=string}
        measure()
    }
    override func setFrameSize(_ newSize:NSSize) {
        let oldWidth=frame.width
        super.setFrameSize(newSize)
        if abs(oldWidth-newSize.width)>0.5 {measure()}
    }
    func measure() {
        guard let layout = layoutManager, let container = textContainer, bounds.width > 0 else {return}
        layout.ensureLayout(for:container)
        let lines = max(layout.usedRect(for:container).height,layout.extraLineFragmentRect.maxY)
        let h = min(76,max(33,ceil(lines)+14))
        if h != lastHeight {lastHeight=h;viewHeight?(h)}
    }
}

struct NativeMessageField: NSViewRepresentable {
    @ObservedObject var model: Conversation
    @Binding var focused: Bool
    @Binding var height: CGFloat

    func makeNSView(context: Context) -> NSScrollView {
        let scroll=NSScrollView()
        scroll.borderType = .noBorder
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = false
        scroll.hasHorizontalScroller = false
        let editor=MessageEditor(frame:NSRect(x:0,y:0,width:250,height:33))
        editor.model=model
        editor.isRichText=false
        editor.importsGraphics=false
        editor.isEditable=true
        editor.isSelectable=true
        editor.isAutomaticSpellingCorrectionEnabled=false
        editor.isAutomaticTextReplacementEnabled=false
        editor.isAutomaticQuoteSubstitutionEnabled=false
        editor.isAutomaticDashSubstitutionEnabled=false
        editor.isContinuousSpellCheckingEnabled=false
        editor.usesFindPanel=false
        editor.allowsUndo=true
        editor.drawsBackground=false
        editor.textColor=NSColor(calibratedWhite:0.11,alpha:1)
        editor.insertionPointColor = .black
        editor.font = .systemFont(ofSize:14)
        editor.textContainerInset = NSSize(width:9,height:7)
        editor.textContainer?.lineFragmentPadding=0
        editor.textContainer?.containerSize = NSSize(width:250,height:CGFloat.greatestFiniteMagnitude)
        editor.textContainer?.widthTracksTextView=true
        editor.minSize=NSSize(width:0,height:33)
        editor.maxSize=NSSize(width:CGFloat.greatestFiniteMagnitude,height:CGFloat.greatestFiniteMagnitude)
        editor.isVerticallyResizable=true
        editor.isHorizontallyResizable=false
        editor.autoresizingMask=[.width]
        editor.setAccessibilityLabel("和小夹聊天")
        editor.focusChanged = { value in DispatchQueue.main.async {focused=value} }
        editor.viewHeight = { value in DispatchQueue.main.async {height=value} }
        scroll.documentView=editor
        return scroll
    }
    func updateNSView(_ scroll:NSScrollView,context:Context) {
        guard let editor=scroll.documentView as? MessageEditor else{return}
        // Never rewrite the field during Chinese/Japanese IME composition or
        // update the selection during unrelated animation frame changes.
        if !editor.hasMarkedText() && editor.string != model.text {
            editor.syncing=true
            editor.string=model.text
            editor.undoManager?.removeAllActions()
            editor.setSelectedRange(NSRange(location:editor.string.utf16.count,length:0))
            editor.scrollRangeToVisible(editor.selectedRange())
            editor.syncing=false
            editor.measure()
        }
        if editor.requested != model.focus {
            editor.requested=model.focus
            DispatchQueue.main.async { [weak editor] in
                guard let editor,let chat=editor.window as? ChatWindow,chat.isKeyWindow,
                      chat.editor === editor else {return}
                chat.requestEditing()
            }
        }
    }
}
