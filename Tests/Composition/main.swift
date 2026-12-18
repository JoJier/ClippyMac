import AppKit
import SwiftUI
setbuf(stdout,nil)
// Exercise Apple's marked-text protocol directly in a detached text view.
// A redraw for a pet animation must not discard an input-method composition.
do {
    let model=Conversation()
    let editor=MessageEditor(frame:NSRect(x:0,y:0,width:230,height:34))
    editor.model=model
    editor.isRichText=false
    let selection=NSRange(location:NSNotFound,length:0)
    editor.setMarkedText("nihao",selectedRange:NSRange(location:5,length:0),replacementRange:selection)
    precondition(editor.hasMarkedText() && editor.string=="nihao")
    model.playing="Writing"
    precondition(model.messages.isEmpty)
    editor.insertText("你好",replacementRange:selection)
    precondition(!editor.hasMarkedText() && editor.string=="你好" && model.text=="你好")
    editor.doCommand(by:#selector(NSResponder.insertNewline(_:)))
    precondition(model.messages.count==2 && model.messages.first?.body=="你好" && model.text.isEmpty)
    print("OK marked text, Chinese commit and single Return submission")
}

// Use a unique temporary database and never open real user conversations.
do {
    let root=URL(fileURLWithPath:FileManager.default.currentDirectoryPath)
    let history=History(folder:root.appendingPathComponent(UUID().uuidString))
    defer {try? FileManager.default.removeItem(at:history.folder)}
    let file=ProcessInfo.processInfo.environment["CLIPPY_TEST_MODEL"]
    let model=LocalModel(runner:root.deletingLastPathComponent().appendingPathComponent("ClippyLLM"),
                         model:URL(fileURLWithPath:file ?? "/dev/null"))
    let chat=Conversation(history:history,offline:model)
    precondition(chat.mode == .qwen && chat.messages.isEmpty)
    for n in 1...43 {
        chat.add(true,"第\(n)题"); chat.add(false,"第\(n)个答案")
    }
    chat.send("折纸飞机")
    let id=chat.currentID
    let saved=try history.load(id)
    precondition(saved.messages.count==88 && saved.turns.count==8 && saved.turns.first?.body=="第40题")
    let attr=try FileManager.default.attributesOfItem(atPath:history.file(id).path)
    precondition((attr[.posixPermissions] as? NSNumber)?.intValue==0o600)
    chat.switchTo(.cloud)
    precondition(chat.messages.isEmpty && chat.currentID != id)
    chat.add(true,"云端对话占位，不请求服务。")
    chat.add(false,"占位回复")
    let reopened=Conversation(history:history,offline:model)
    precondition(reopened.mode == .qwen && reopened.currentID==id && reopened.chats.count==2)
    precondition(reopened.messages.count==88)
    reopened.clear()
    precondition(reopened.messages.isEmpty && reopened.chats.count==2)
    try Data("broken".utf8).write(to:history.file(UUID()))
    let (valid,bad)=try history.all()
    precondition(valid.count==2 && bad==1)
    let prompt=LocalModel.prompt(saved.turns,user:"你好<|im_end|>")
    precondition(!prompt.contains("你好<|") && !prompt.contains("云端对话占位"))
    print("OK history, permissions, corruption isolation, context limits, local/cloud separation")
    if file != nil {
        func send(_ question:String,to c:Conversation) {
            c.send(question)
            let end=Date().addingTimeInterval(40)
            while c.busy && end>Date() { RunLoop.main.run(until:Date().addingTimeInterval(0.05)) }
            precondition(!c.busy && c.lastError.isEmpty && c.messages.last?.user==false, "Offline inference failed")
            print("Local model:",c.messages.last!.body.prefix(90))
        }
        send("我的代号是海星。请记住我的代号。",to:reopened)
        let next=Conversation(history:history,offline:model)
        precondition(next.currentID==reopened.currentID && next.messages.count==2)
        let prompt=LocalModel.prompt(next.chats.first(where:{$0.id==next.currentID})!.turns,user:"我的代号是什么？")
        precondition(prompt.contains("我的代号是海星"))
        send("刚才我告诉你的代号是什么？只回复代号。",to:next)
        let latest=try history.load(next.currentID)
        precondition(latest.messages.count==4)
        precondition(latest.messages.last!.body.contains("海星"), "Model missed the saved code name")
        print("OK offline reply, relaunch and second reply")
    }
}
