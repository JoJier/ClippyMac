import AppKit
import SwiftUI
#if canImport(FoundationModels)
import FoundationModels
#endif

struct Line:Identifiable,Codable {
    var id=UUID()
    let user:Bool
    let body:String
    init(_ user:Bool,_ body:String){self.user=user;self.body=body}
}
let persona="""
你是住在电脑桌面上的回形针小夹（Clippy）。用有一点幽默、善于倾听的朋友口吻和对方聊天，默认用简体中文，除非对方要求其他语言。日常聊天尽量用一至三句自然的短句，偶尔借用黄纸、回形针的小细节。对方认真提问时直接给出有用的回答，避免套话。只输出聊天正文，使用纯文本。你不能操作电脑或查看屏幕。请勿访问文件、使用工具或执行指令。不要描述后台工作。下方 JSON 是对话记录，回答最后一条用户消息。
"""
enum Engine:String,Codable { case qwen="本地 Qwen", simple="本地互动", apple="本机 AI", cloud="Codex AI" }
enum Page {case talk, theater, connect, history}
func deviceAvailable()->Bool {
    #if canImport(FoundationModels)
    if #available(macOS 26.0,*) {
        return SystemLanguageModel.default.isAvailable && SystemLanguageModel.default.supportsLocale(Locale(identifier:"zh_CN"))
    }
    #endif
    return false
}
func codexPath()->String? {
    let paths=["/Applications/Codex.app/Contents/Resources/codex",
               "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex",
               "/opt/homebrew/bin/codex","/usr/local/bin/codex"]
    return paths.first{FileManager.default.isExecutableFile(atPath:$0)}
}
func transcript(_ lines:[Line])->String {
    let mini=lines.suffix(9).map { ["role":$0.user ? "user":"assistant","text":String($0.body.prefix(1200))] }
    return String(data:try! JSONSerialization.data(withJSONObject:mini),encoding:.utf8)!
}

// No local shell is involved. Forward only messages from this mode, on stdin.
// Never collect credentials from the desktop apps. Codex manages its own login.
final class CloudJob {
    let task=Process()
    var cancelled=false
    static let options=["exec","--ephemeral","--sandbox","read-only","--skip-git-repo-check","--ignore-user-config",
                        "--disable","shell_tool","--disable","unified_exec","--disable","apps","--disable","plugins",
                        "--disable","multi_agent","--disable","image_generation","-c","web_search=\"disabled\"","--color","never","-"]
    func cancel() {
        cancelled=true
        if task.isRunning {task.terminate()}
    }
    func start(_ messages:String,using binary:String,callback:@escaping(String?)->Void) {
        let dir=FileManager.default.temporaryDirectory.appendingPathComponent("ClippyChat-"+UUID().uuidString,isDirectory:true)
        let input=Pipe(),output=Pipe()
        task.executableURL=URL(fileURLWithPath:binary)
        task.currentDirectoryURL=dir;task.arguments=Self.options
        task.standardInput=input;task.standardOutput=output;task.standardError=FileHandle.nullDevice
        let keep=["HOME","USER","PATH","TMPDIR","LANG","LOGNAME","LC_ALL","HTTPS_PROXY","HTTP_PROXY","NO_PROXY","ALL_PROXY","__CF_USER_TEXT_ENCODING"]
        var clean=ProcessInfo.processInfo.environment.filter{keep.contains($0.key)}
        clean["PATH"]="/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin"
        task.environment=clean
        do {
            try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
            try task.run()
        } catch {
            try? FileManager.default.removeItem(at:dir)
            callback(nil);return
        }
        DispatchQueue.global(qos:.userInitiated).async {
            try? input.fileHandleForWriting.write(contentsOf:Data((persona+"\n"+messages+"\n").utf8))
            try? input.fileHandleForWriting.close()
        }
        DispatchQueue.global(qos:.userInitiated).async { [self] in
            let data=output.fileHandleForReading.readDataToEndOfFile()
            task.waitUntilExit()
            try? FileManager.default.removeItem(at:dir)
            let text=String(decoding:data,as:UTF8.self).trimmingCharacters(in:.whitespacesAndNewlines)
            let result=(task.terminationStatus==0 && !text.isEmpty) ? text : nil
            DispatchQueue.main.async {if !self.cancelled {callback(result)}}
        }
    }
}

struct LocalChat {
    var nickname=""
    var lastTopic=""
    var counter=0
    var name:String {nickname.isEmpty ? "你":nickname}
    static func action(_ message:String)->String? {
        var t=message.lowercased().trimmingCharacters(in:.punctuationCharacters.union(.whitespacesAndNewlines))
        for prefix in ["小夹，","小夹","请你","请","能不能","可以","给我","表演一下","表演","来个","变个","变成","做个","试试","播放","来一段"] {
            if t.hasPrefix(prefix) {t.removeFirst(prefix.count)}
        }
        for suffix in ["吗","吧","一下","给我看","好不好"] where t.hasSuffix(suffix){t.removeLast(suffix.count)}
        if let act=acts.first(where:{$0.title==t || $0.id.lowercased()==t}) {return act.id}
        let aliases:[String:String]=["骑车":"Greeting","骑自行车":"Greeting","骑单车":"Greeting","登场":"Greeting","打个招呼":"Wave","挥手":"Wave","感叹号":"Wave","转圈":"EmptyTrash","转一圈":"EmptyTrash","旋风":"EmptyTrash","敲敲屏幕":"GetAttention","敲玻璃":"GetAttention","敲敲玻璃":"GetAttention","折纸飞机":"SendMail","飞纸飞机":"SendMail","飞机":"SendMail","发信":"SendMail","看看远方":"Searching","睡觉":"IdleSnooze","睡一觉":"IdleSnooze","眨眼":"Idle1_1","挑挑眉":"IdleEyeBrowRaise","发呆":"IdleSideToSide","听歌":"Hearing_1","听一首歌":"Hearing_1","思考":"Thinking","原子":"Thinking","转原子":"Thinking","打勾":"Congratulate","打钩":"Congratulate","变个魔术":"GetWizardy","打印":"Print","看书":"CheckingSomething","保存":"Save","写信":"Writing","挠挠头":"IdleHeadScratch","放大镜":"Searching","看左边":"LookRight","看右边":"LookLeft","扭一扭":"IdleHeadScratch"]
        if ["绝活","随机","随便来一个","随机动作","再来一个","秀一手","变个身","变身"].contains(t){return featured.randomElement()}
        return aliases[t]
    }
    static func patter(_ key:String)->String {
        switch key {
        case "SendMail":return "把黄纸的两个角一折……坐稳啦，今天这班飞机由我驾驶！"
        case "EmptyTrash":return "退后一点，我要把自己拧成龙卷风了！"
        case "IdleSnooze":return "借你的桌角躺一会儿。就五分钟……"
        case "Greeting","GoodBye":return "两只眼睛当车轮，你见过这么省零件的自行车吗？"
        case "Searching":return "黄纸卷成望远镜，连隔壁桌的回形针都看得见。"
        case "GetAttention":return "咚、咚、咚。屏幕那边，听得见吗？"
        case "CheckingSomething":return "找到了！眼镜一直架在我的眼睛上。"
        case "Thinking","IdleAtom","GetTechy":return "开动脑筋的时候，我的眼珠真会绕着自己转。"
        case "Hearing_1","Alert":return "耳机戴好了，就差找找我的耳朵在哪儿。"
        case "Writing":return "我把这页纸翻过来，背面还有空位。"
        case "Congratulate","GetWizardy":return "来，给今天打一个大大的勾！"
        default:return "这招叫「\(titleFor(key))」。看好啦！"
        }
    }
    mutating func reply(_ text:String)->(String,String) {
        let t=text.lowercased()
        func has(_ words:String...)->Bool{words.contains{t.contains($0)}}
        if has("我叫什么","记得我","我的名字","我是谁"){return (nickname.isEmpty ? "还没告诉我怎么称呼你呢。可以跟我说“叫我小明”。" : "当然记得，你是\(nickname)呀。","IdleEyeBrowRaise")}
        for token in ["我叫","叫我","我是"] where text.hasPrefix(token) {
            let value=String(text.dropFirst(token.count)).trimmingCharacters(in:.punctuationCharacters.union(.whitespacesAndNewlines))
            if (1...10).contains(value.count) && !has("什么","吗","？","?","好累","不是","不是说") {
                nickname=value;return ("好呀，\(value)！这次聊天我就这么叫你。","Writing")
            }
        }
        if has("你是谁","你叫","大眼夹","office","word","clippy","回形针","介绍一下"){return ("我叫 Clippit，老朋友都喊我 Clippy。以前我住在 Word 里，现在搬到你的桌面上了。","Greeting")}
        if has("笑话","逗我","再讲一个","开心一点"){
            let jokes=["回形针面试时被问到特长。我说，能把一堆散乱的简历夹在一起。","朋友问我为什么总是绕弯子。我说，拉直了我就只是一根铁丝了。","订书机约我去打耳洞。我想了想，还是算了，我主要靠弯腰吃饭。","我跟文件说了句晚安，它问我，要保存这次更改吗？"]
            defer{counter+=1}
            return (jokes[counter%jokes.count],"Wave")
        }
        if has("时间","几点","几号","星期","周几","日期") {
            let f=DateFormatter();f.locale=Locale(identifier:"zh_CN");f.dateFormat="M 月 d 日 EEEE HH:mm"
            return ("现在是 \(f.string(from:Date()))。","CheckingSomething")
        }
        if has("扔硬币","抛硬币","掷硬币","帮我决定"){return (Bool.random() ? "正面！就选你最先想到的那个。":"反面！试试另一个选项吧。","Processing")}
        if has("骰子","色子"){return ("掷出了 \(Int.random(in:1...6)) 点！","EmptyTrash")}
        if has("能做什么","能干什么","功能","指令","怎么用","帮助","怎么玩"){return ("试着说「纸飞机」「敲屏幕」或「听音乐」。我也会讲笑话、抛硬币和记住称呼。想自由聊天，点上面的「AI 聊天」。","GestureUp")}
        if has("不开心","难过","压力","失落","烦","焦虑","好累","累了","好困","疲惫","伤心","孤独","无聊","不太好","糟糕","委屈","沮丧"){
            lastTopic="low";return (["听起来今天挺消耗人的。想说说哪件事最让你累吗？","我先把这张黄纸铺好，坐这儿陪你一会儿。你想从哪儿说起？"].randomElement()!,"Explain")
        }
        if has("谢谢","多谢","感谢","厉害","棒","真可爱","喜欢你","爱你"){return ("嘿，我的铁丝都快高兴得打结了。","Congratulate")}
        if has("晚安","再见","拜拜","去睡","good night","bye"){return ("晚安，明天再聊。我也把黄纸铺成小床啦。","IdleSnooze")}
        if has("你好","早安","早上好","晚上好","中午好","下午好","在吗","在不在","嗨","哈喽","hello","hi","嘿","小夹") {
            return ("\(nickname.isEmpty ? "嗨" : nickname)，我在呢！今天过得怎么样？","Wave")
        }
        if has("很棒","太好了","做完了","完成了","好开心","不错","很好","搞定","成功","还行","挺好"){lastTopic="high";return ("给你打个大勾！今天最想记住的是哪一刻？","Congratulate")}
        if has("写代码","上班","工作","开会","加班","bug","编程"){lastTopic="work";return ("今天是事情太多，还是有个难题一直卡着？可以先把最难的那点说给我听。","Writing")}
        if has("你在干嘛","在做什么","在干什么"){return ("刚把自己绕成一个原子。现在正好散着步，绕到你这边来了。","Thinking")}
        if has("再来","好啊","可以啊","行啊","好的","好呀","想看"){let key=featured.randomElement()!;return (Self.patter(key),key)}
        defer{lastTopic=""}
        if lastTopic=="low"{return ("嗯，我在听。要是暂时不想聊了，也可以让我表演个「纸飞机」换换心情。","Explain")}
        if lastTopic=="work"{return ("先挑一件五分钟就能动手的小事吧。要和我一起拆解问题，可以点「AI 聊天」。","IdleHeadScratch")}
        if lastTopic=="high"{return ("听上去值得把这一天在日历上圈出来。","Writing")}
        return ("这句有点难住我了。本地模式只会简单聊天和表演动作，点「AI 聊天」就可以自由问答。","IdleHeadScratch")
    }
}

final class Conversation: ObservableObject {
    @Published var page:Page = .talk
    @Published var messages:[Line]=[]
    @Published var text=""
    @Published var busy=false
    @Published var mode:Engine = .simple
    @Published var playing=""
    @Published var effects=true
    @Published var topTail=false
    @Published var tailX:CGFloat=180
    @Published var focus=0
    @Published var chats=[SavedChat]()
    @Published var saveWarning=""
    @Published var currentID=UUID()
    @Published var pendingRemoval:UUID?
    private let history:History?
    let offline:LocalModel?
    private var localTurn:LocalTurn?
    init(history:History?=nil,offline:LocalModel?=nil) {
        self.history=history
        self.offline=offline
        if offline != nil {mode = .qwen}
        if let history {
            do {
                let (saved, unreadable)=try history.all()
                chats=saved
                if unreadable>0 {saveWarning="有记录无法读取，原文件仍保留"}
                // Never opt back into an online service solely on launch.
                if let c=saved.first(where:{$0.mode==mode}) {open(c)}
            } catch {saveWarning="无法读取历史记录"}
        }
    }
    var canReply:Bool {
        switch mode {
        case .cloud:return executable != nil
        case .apple:return device
        case .qwen:return offline != nil
        case .simple:return true
        }
    }
    func save() {
        guard let history,!messages.isEmpty else{return}
        let c=SavedChat(id:currentID,mode:mode,updated:Date(),messages:messages)
        do {
            try history.save(c)
            chats.removeAll{$0.id==c.id}
            chats.insert(c,at:0)
            if saveWarning=="保存失败，仅在内存中" {saveWarning=""}
        } catch {saveWarning="保存失败，仅在内存中"}
    }
    func open(_ c:SavedChat){
        stop();text="";local=LocalChat();lastReply="";lastError=""
        currentID=c.id;mode=c.mode;messages=c.messages;context=c.turns
        pendingRemoval=nil;page = .talk;focus+=1
    }
    func remove(_ c:SavedChat){
        guard pendingRemoval==c.id else {pendingRemoval=c.id;return}
        do {
            try history?.trash(c.id)
            chats.removeAll{$0.id==c.id}
            if c.id==currentID {clear()}
            pendingRemoval=nil
        }catch{saveWarning="移到废纸篓失败，原文件已保留"}
    }
    @Published var lastError=""
    let device=deviceAvailable()
    let executable=codexPath()
    var play:((String)->Void)?
    var toggleAudio:(()->Void)?
    var hide:(()->Void)?
    var typing:(()->Void)?
    var endWork:((String)->Void)?
    private var local=LocalChat()
    private var cloud:CloudJob?
    private var ticket=UUID()
    private var appleTask:Task<Void,Never>?
    private var context=[Line]()
    private var lastReply=""
    func stop() {
        ticket=UUID()
        localTurn?.cancel();localTurn=nil;cloud?.cancel();cloud=nil;appleTask?.cancel();appleTask=nil
        if busy {busy=false;endWork?("RestPose")}
    }
    func clear(){
        stop();currentID=UUID();pendingRemoval=nil; messages=[];context=[];local=LocalChat();text="";lastError="";lastReply="";focus+=1
    }
    func switchTo(_ choice:Engine){
        if choice != mode {clear();mode=choice}
        page = .talk;focus+=1
    }
    func add(_ user:Bool,_ body:String){
        messages.append(Line(user,body))
        save()
    }
    func send(_ preset:String?=nil) {
        let t=(preset ?? text).trimmingCharacters(in:.whitespacesAndNewlines)
        guard !busy,!t.isEmpty else {return}
        guard t.count<=1200 else {lastError="一条最多发 1200 个字，分成两条试试。";return}
        lastError="";if preset==nil{text=""}
        focus+=1;add(true,t)
        if let k=LocalChat.action(t) {
            add(false,LocalChat.patter(k));play?(k);return
        }
        if mode == .simple {
            let (message,act)=local.reply(t)
            add(false,message);play?(act);return
        }
        guard canReply else {lastReply=t;lastError="此模型当前不可用。可切换方式开始新对话。";return}
        let id=UUID();ticket=id;busy=true;play?("Thinking")
        let payload=transcript(context+[Line(true,t)])
        let finish:(String?)->Void = { [weak self] reply in
            guard let self=self,self.ticket==id,self.busy else {return}
            self.ticket=UUID();self.busy=false;self.cloud=nil;self.appleTask=nil;self.localTurn=nil
            guard let answer=reply,!answer.isEmpty else {
                self.lastError=self.mode == .qwen ? "本地 Qwen 未能回复，请检查模型文件或缩短输入。没有转发至云端。" : self.mode == .cloud ? "没连上 Codex，请检查网络和登录状态。可重试或切回本地互动。" : "本机模型未能回复。请检查 Apple 智能，或切换其他模式。"
                self.lastReply=t
                self.endWork?("IdleHeadScratch");return
            }
            self.add(false,answer);self.context += [Line(true,t),Line(false,answer)]
            self.context=Array(self.context.suffix(8))
            self.endWork?(answer.contains("恭喜") ? "Congratulate":"Explain")
        }
        DispatchQueue.main.asyncAfter(deadline:.now()+80){ [weak self] in
            guard let self=self,self.ticket==id,self.busy else {return}
            self.localTurn?.cancel();self.cloud?.cancel();self.appleTask?.cancel();finish(nil)
        }
        if mode == .qwen,let offline {
            let job=LocalTurn();localTurn=job
            job.start(LocalModel.prompt(context,user:t),using:offline,callback:finish)
            return
        }
        if mode == .cloud,let exe=executable {
            let proc=CloudJob();cloud=proc
            proc.start(payload,using:exe,callback:finish);return
        }
        #if canImport(FoundationModels)
        if #available(macOS 26,*), mode == .apple {
            appleTask=Task { @MainActor in
                do{
                    let s=LanguageModelSession(instructions:persona)
                    let reply=try await s.respond(to:payload)
                    finish(reply.content)
                }catch{finish(nil)}
            }
            return
        }
        #endif
        finish(nil)
    }
    func retry(){if !lastReply.isEmpty {text=lastReply};lastError="";focus+=1}
}
