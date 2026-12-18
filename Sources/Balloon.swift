import SwiftUI
import AppKit

let ink=Color(red:0.115,green:0.112,blue:0.088)
let linkBlue=Color(red:0.025,green:0.185,blue:0.54)
let paper=Color(red:1,green:1,blue:0.866)
let panelWidth:CGFloat=354
let panelHeight:CGFloat=346
let pointSize:CGFloat=20

struct BalloonShape:Shape {
    let x:CGFloat
    let top:Bool
    func path(in r:CGRect)->Path{
        var p=Path()
        let w=r.width,h=r.height-pointSize
        let mid=min(w-41,max(42,x)),a=mid-16,b=mid+10
        p.move(to:.init(x:14,y:0))
        p.addLine(to:.init(x:w-14,y:0))
        p.addQuadCurve(to:.init(x:w,y:14),control:.init(x:w,y:0))
        p.addLine(to:.init(x:w,y:h-14))
        p.addQuadCurve(to:.init(x:w-14,y:h),control:.init(x:w,y:h))
        p.addLine(to:.init(x:b,y:h))
        p.addLine(to:.init(x:mid+8,y:h+pointSize))
        p.addLine(to:.init(x:a,y:h))
        p.addLine(to:.init(x:14,y:h))
        p.addQuadCurve(to:.init(x:0,y:h-14),control:.init(x:0,y:h))
        p.addLine(to:.init(x:0,y:14))
        p.addQuadCurve(to:.init(x:14,y:0),control:.zero)
        p.closeSubpath()
        if top {return p.applying(CGAffineTransform(a:1,b:0,c:0,d:-1,tx:0,ty:r.height))}
        return p
    }
}
struct RetroButton:ButtonStyle {
    var primary=false
    func makeBody(configuration c:Configuration)->some View {
        c.label.font(.system(size:13,weight:.medium))
            .foregroundStyle(ink)
            .padding(.horizontal,11).frame(height:29)
            .background(c.isPressed ? Color(white:0.81) : primary ? Color(red:1,green:0.90,blue:0.56) : Color(red:0.94,green:0.93,blue:0.885))
            .overlay(Rectangle().strokeBorder(.white.opacity(0.9),lineWidth:1))
            .overlay(alignment:.bottom){Rectangle().fill(ink.opacity(0.38)).frame(height:1)}
            .overlay(alignment:.trailing){Rectangle().fill(ink.opacity(0.38)).frame(width:1)}
            .clipShape(RoundedRectangle(cornerRadius:4))
            .overlay(RoundedRectangle(cornerRadius:4).strokeBorder(ink.opacity(0.78),lineWidth:1))
            .contentShape(Rectangle())
    }
}
struct MiniButton:View {
    let symbol:String,label:String
    var selected=false
    let action:()->Void
    @State private var hover=false
    var body:some View {
        Button(action:action){
            Image(systemName:symbol).font(.system(size:13,weight:.medium)).frame(width:26,height:26)
                .background((hover || selected) ? ink.opacity(0.095):.clear,in:RoundedRectangle(cornerRadius:5))
                .contentShape(Rectangle())
        }.help(label).accessibilityLabel(label).onHover{hover=$0}
    }
}
struct OptionLink:View {
    let title:String
    let action:()->Void
    @State var hover=false
    var body:some View {
        Button(action:action){
            HStack(spacing:11){
                Rectangle().fill(hover ? linkBlue : Color(red:0.23,green:0.40,blue:0.81))
                    .frame(width:6,height:6).rotationEffect(.degrees(45)).padding(.leading,3)
                Text(title).font(.system(size:14)).underline(hover).foregroundStyle(linkBlue)
                Spacer()
            }.frame(minHeight:27).contentShape(Rectangle())
        }.onHover{hover=$0}
    }
}
struct Thumbnail:View {
    var act:Act
    var selected:Bool
    @State private var hover=false
    var body:some View {
        VStack(spacing:1) {
            Image(decorative:Archive.shared.poster(act),scale:1)
                .resizable().interpolation(.high).scaledToFit().frame(width:68,height:51)
            Text(act.title).font(.system(size:11.5,weight:selected ? .semibold:.regular)).lineLimit(1)
                .foregroundStyle(selected ? linkBlue : ink)
        }.padding(.vertical,4).frame(maxWidth:.infinity)
        .background(selected ? Color(red:1,green:0.92,blue:0.57) : hover ? Color.white.opacity(0.84) : .clear,in:RoundedRectangle(cornerRadius:7))
        .overlay(RoundedRectangle(cornerRadius:7).stroke(selected ? ink.opacity(0.6):.clear))
        .contentShape(Rectangle()).onHover{hover=$0}
    }
}
struct MotionPicker:View {
    @ObservedObject var m:Conversation
    var body:some View{
        VStack(spacing:5){
            ScrollView {
                VStack(alignment:.leading,spacing:10){
                    ForEach(sections.indices,id:\.self){idx in
                        Text(sections[idx].0).font(.system(size:12,weight:.semibold)).foregroundStyle(ink.opacity(0.72)).padding(.top,4)
                        LazyVGrid(columns:Array(repeating:GridItem(.flexible(),spacing:4),count:4),spacing:4){
                            ForEach(sections[idx].1){a in
                                Button{m.play?(a.id)}label:{Thumbnail(act:a,selected:a.id==m.playing)}.help(a.id).accessibilityLabel(a.title)
                            }
                        }
                    }
                }.padding(.horizontal,2).padding(.bottom,5)
            }.frame(maxHeight:.infinity)
            Divider()
            HStack(spacing:10){
                Text(m.playing.isEmpty ? "43 个动作" : "正在播放 · "+titleFor(m.playing)).font(.system(size:12)).foregroundStyle(ink.opacity(0.75)).lineLimit(1)
                Spacer()
                Button("随机播放"){m.play?(featured.randomElement()!)}.buttonStyle(RetroButton())
                Button("返回聊天"){m.page = .talk}.buttonStyle(RetroButton(primary:true))
            }.padding(.top,3)
        }
    }
}
struct ProviderChoice:View {
    @ObservedObject var m:Conversation
    func choice(_ mode:Engine,_ detail:String,_ enabled:Bool)->some View {
        Button{m.switchTo(mode)}label:{
            HStack(alignment:.center,spacing:9){
                Image(systemName:m.mode == mode ? "checkmark.circle.fill":"circle")
                    .foregroundStyle(linkBlue)
                VStack(alignment:.leading,spacing:3){
                    Text(mode.rawValue).font(.system(size:13.5,weight:.semibold))
                    Text(detail).font(.system(size:11.5)).foregroundStyle(ink.opacity(0.7))
                        .fixedSize(horizontal:false,vertical:true)
                }
                Spacer(minLength:0)
            }.padding(.horizontal,8).padding(.vertical,6)
             .background(m.mode == mode ? Color.yellow.opacity(0.22):Color.white.opacity(0.4),in:RoundedRectangle(cornerRadius:7))
             .contentShape(Rectangle())
        }.disabled(!enabled).opacity(enabled ? 1:0.56)
    }
    var body:some View {
        VStack(alignment:.leading,spacing:6){
            ScrollView {
                VStack(alignment:.leading,spacing:6){
                    choice(.qwen,m.offline==nil ? "缺少本地模型文件，暂不可用":"Qwen3 0.6B · 在 Mac 上离线回答",m.offline != nil)
                    choice(.simple,"内置口令和简单对话，无需模型",true)
                    if m.device {choice(.apple,"使用 Apple 智能在本机回答",true)}
                    choice(.cloud,m.executable==nil ? "未找到 Codex" : "在线使用 Codex 额度。新消息和本会话最近 4 轮问答发给 OpenAI。",m.executable != nil)
                }
            }
            HStack(spacing:10){
                Text("切换会另开对话，原记录留在本机。").font(.system(size:11.5)).foregroundStyle(ink.opacity(0.75)).fixedSize(horizontal:false,vertical:true)
                Spacer(minLength:0)
                Button("返回"){m.page = .talk}.buttonStyle(RetroButton())
            }
        }
    }
}

struct HistoryPane:View {
    @ObservedObject var m:Conversation
    @State private var query=""
    private var filtered:[SavedChat] {
        if query.isEmpty {return m.chats}
        return m.chats.filter { chat in chat.messages.contains{$0.body.localizedCaseInsensitiveContains(query)} }
    }
    var body:some View {
        VStack(spacing:8){
            HStack{
                Image(systemName:"magnifyingglass").foregroundStyle(ink.opacity(0.55))
                TextField("搜索本机聊天记录",text:$query).textFieldStyle(.plain).font(.system(size:13))
                if !query.isEmpty {Button{query=""}label:{Image(systemName:"xmark.circle.fill")}}
            }.padding(7).background(Color.white,in:RoundedRectangle(cornerRadius:6))
             .overlay(RoundedRectangle(cornerRadius:6).strokeBorder(ink.opacity(0.28)))
            if filtered.isEmpty {
                Spacer()
                Text(m.chats.isEmpty ? "发出第一条消息后，它会出现在这里。":"没有找到匹配的对话").foregroundStyle(ink.opacity(0.65)).font(.system(size:13))
                Spacer()
            } else {
                ScrollView{
                    LazyVStack(spacing:4){
                        ForEach(filtered){item in
                            HStack(spacing:3) {
                                if m.pendingRemoval==item.id {
                                    Text("移到废纸篓？").font(.system(size:13)); Spacer()
                                    Button("取消"){m.pendingRemoval=nil}.buttonStyle(RetroButton())
                                    Button("移除"){m.remove(item)}.buttonStyle(RetroButton())
                                } else {
                                    Button{m.open(item)}label:{
                                        VStack(alignment:.leading,spacing:4){
                                            Text(item.title).font(.system(size:13.5,weight:.medium)).lineLimit(1)
                                            HStack(spacing:4){
                                                Text(item.mode.rawValue)
                                                Text("·")
                                                Text(item.updated,format:.dateTime.month().day().hour().minute())
                                                Text("· \(item.messages.count) 条")
                                            }.font(.system(size:11)).foregroundStyle(ink.opacity(0.65)).lineLimit(1)
                                        }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                                    }
                                    MiniButton(symbol:"trash",label:"移除这段对话"){m.remove(item)}
                                }
                            }.padding(.horizontal,8).frame(height:53)
                             .background(item.id==m.currentID ? Color.yellow.opacity(0.26):Color.white.opacity(0.45),in:RoundedRectangle(cornerRadius:6))
                        }
                    }.padding(.trailing,6)
                }
            }
            Divider()
            HStack{
                Text(m.saveWarning.isEmpty ? "仅存本机 · \(m.chats.count) 段":m.saveWarning)
                    .font(.system(size:11)).lineLimit(2)
                Spacer()
                Button("新对话"){m.clear();m.page = .talk}.buttonStyle(RetroButton())
                Button("返回聊天"){m.page = .talk}.buttonStyle(RetroButton(primary:true))
            }
        }.onDisappear{m.pendingRemoval=nil}
    }
}
struct ChatPane:View {
    @ObservedObject var m:Conversation
    @State private var focused=false
    @State private var inputHeight:CGFloat=33
    var welcome:some View {
        VStack(alignment:.leading,spacing:4){
            Text(m.mode == .simple ? "看起来你想找人聊聊天。" : "我在听。今天想聊点什么？")
                .font(.system(size:17,weight:.semibold)).padding(.bottom,3)
            Text(m.mode == .simple ? "我是小夹。想让我做点什么？" : "随时可以叫我表演一个动作。").font(.system(size:14))
                .foregroundStyle(ink.opacity(0.8)).padding(.bottom,7)
            OptionLink(title:"把这张纸折成飞机"){m.send("折纸飞机")}
            OptionLink(title:"来个拿手绝活"){m.send("随机动作")}
            if m.mode == .simple {
                OptionLink(title:"讲个笑话"){m.send("讲个笑话")}
            } else {
                OptionLink(title:"帮我写一封信"){m.send("我想写一封信。你先问我两个问题吧。")}
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading).padding(.bottom,4)
    }
    var messages:some View{
        ScrollViewReader{proxy in
            ScrollView {
                LazyVStack(alignment:.leading,spacing:11) {
                    ForEach(m.messages){msg in
                        HStack(alignment:.top,spacing:6){
                            if msg.user {Spacer(minLength:22)}
                            if !msg.user {
                                Image(systemName:"paperclip").font(.system(size:13,weight:.semibold)).foregroundStyle(linkBlue).padding(.top,3)
                            }
                            Text(msg.body).textSelection(.enabled).font(.system(size:14)).lineSpacing(3)
                                .fixedSize(horizontal:false,vertical:true)
                                .padding(.horizontal,msg.user ? 11:0).padding(.vertical,msg.user ? 7:0)
                                .background(msg.user ? Color(red:1,green:0.93,blue:0.63):.clear,in:RoundedRectangle(cornerRadius:10))
                            if !msg.user {Spacer(minLength:5)}
                        }.frame(maxWidth:.infinity,alignment:msg.user ? .trailing:.leading)
                    }
                    if m.busy {HStack(spacing:7){ProgressView().controlSize(.small);Text("容我想想…").font(.system(size:13))}}
                    Color.clear.frame(height:1).id("end")
                }.padding(.vertical,5).padding(.trailing,4)
            }
            .onAppear{proxy.scrollTo("end",anchor:.bottom)}
            .onChange(of:m.messages.last?.id){_,_ in DispatchQueue.main.async{proxy.scrollTo("end",anchor:.bottom)}}
            .onChange(of:m.busy){_,_ in DispatchQueue.main.async{proxy.scrollTo("end",anchor:.bottom)}}
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:8){
            if m.messages.isEmpty {welcome} else {messages}
            if !m.lastError.isEmpty {
                HStack{Text(m.lastError).font(.system(size:12)).foregroundStyle(Color(red:0.57,green:0.2,blue:0.05)).fixedSize(horizontal:false,vertical:true)
                    Spacer();Button("返回编辑"){m.retry()}.foregroundStyle(linkBlue).font(.system(size:12))}
            }
            HStack(alignment:.bottom,spacing:7){
                NativeMessageField(model:m,focused:$focused,height:$inputHeight)
                    .frame(maxWidth:.infinity).frame(height:inputHeight)
                    .onChange(of:m.text){_,t in if !t.isEmpty {m.typing?()}}
                    .overlay(alignment:.leading){
                        if m.text.isEmpty {
                            Text(m.mode == .simple ? "和小夹说句话…" : "输入你的问题…")
                                .font(.system(size:14)).foregroundStyle(.secondary)
                                .padding(.leading,9).allowsHitTesting(false).accessibilityHidden(true)
                        }
                    }
                    .background(.white,in:RoundedRectangle(cornerRadius:5))
                    .overlay(RoundedRectangle(cornerRadius:5).strokeBorder(focused ? linkBlue.opacity(0.85):ink.opacity(0.5),lineWidth:1))
                Button(m.busy ? "停止":"发送"){if m.busy{m.stop()} else {m.send()}}
                    .buttonStyle(RetroButton(primary:true)).padding(.bottom,2)
            }
            HStack {
                HStack(spacing:5){
                    Circle().fill(m.mode == .cloud ? linkBlue: Color(red:0.25,green:0.49,blue:0.28)).frame(width:6,height:6)
                    Text(!m.saveWarning.isEmpty ? m.saveWarning : m.mode == .qwen ? "Qwen3 0.6B · 离线 · 本机保存" : "\(m.mode.rawValue) · 本机保存").lineLimit(1)
                }
                Spacer()
                Button("历史"){m.page = .history}.foregroundStyle(linkBlue)
                if !m.messages.isEmpty {Button("新对话"){m.clear()}.foregroundStyle(linkBlue)}
            }.font(.system(size:11.5)).foregroundStyle(ink.opacity(0.68))
        }
    }
}
struct Balloon:View{
    @ObservedObject var m:Conversation
    var body:some View{
        let shape=BalloonShape(x:m.tailX,top:m.topTail)
        VStack(spacing:8){
            HStack(spacing:5) {
                Image(systemName:"paperclip").font(.system(size:15,weight:.semibold))
                Text(m.page == .theater ? "动作集":m.page == .history ? "聊天记录":"小夹").font(.system(size:15,weight:.semibold))
                Spacer()
                Button{m.page=m.page == .connect ? .talk:.connect}label:{
                    HStack(spacing:4){Image(systemName:"sparkles").font(.system(size:12));Text(m.mode == .simple ? "AI 聊天":m.mode.rawValue).font(.system(size:12,weight:.medium))}
                        .foregroundStyle(linkBlue).padding(.horizontal,5).frame(height:26).contentShape(Rectangle())
                }.help("聊天方式")
                MiniButton(symbol:"clock.arrow.circlepath",label:"聊天记录",selected:m.page == .history){m.page=m.page == .history ? .talk:.history}
                MiniButton(symbol:"film",label:"动作集",selected:m.page == .theater){m.page=m.page == .theater ? .talk:.theater}
                MiniButton(symbol:m.effects ? "speaker.wave.2":"speaker.slash",label:m.effects ? "关闭音效":"打开音效"){m.toggleAudio?()}
                MiniButton(symbol:"xmark",label:"收起对话"){m.hide?()}
            }
            Rectangle().fill(ink.opacity(0.19)).frame(height:1)
            switch m.page {
            case .talk:ChatPane(m:m)
            case .theater:MotionPicker(m:m)
            case .connect:ProviderChoice(m:m)
            case .history:HistoryPane(m:m)
            }
        }.buttonStyle(.plain).foregroundStyle(ink)
        .padding(.horizontal,17).padding(.top,11).padding(.bottom,15)
        .frame(width:panelWidth-4,height:panelHeight-4)
        .padding(m.topTail ? .top:.bottom,pointSize)
        .background(shape.fill(paper)).overlay(shape.stroke(ink,lineWidth:1.4))
        .frame(width:panelWidth,height:panelHeight+pointSize)
        .environment(\.colorScheme,.light)
    }
}
