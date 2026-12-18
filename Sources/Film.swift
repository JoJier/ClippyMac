import AppKit
import AVFoundation

struct Branches: Decodable {
    struct Choice: Decodable { let frameIndex, weight: Int }
    let branches: [Choice]
}
struct Frame: Decodable {
    // One archival idle beat has zero duration and a 91% self-loop.
    var displayMS:Int {max(10,duration)}
    let duration: Int
    let images: [[Int]]?
    let branching: Branches?
    let exitBranch: Int?
    let sound: String?
    var rect: CGRect? {
        guard let p = images?.first else { return nil }
        return CGRect(x:p[0],y:p[1],width:124,height:93)
    }
}
struct Reel: Decodable { let frames:[Frame] }
struct Catalog: Decodable { let animations:[String:Reel] }

struct Act: Identifiable {
    let id:String, title:String, sample:Int
    init(_ id:String,_ title:String,_ sample:Int){self.id=id;self.title=title;self.sample=sample}
}
let sections:[(String,[Act])] = [
    ("招牌动作",[
        Act("SendMail","纸飞机",22), Act("EmptyTrash","龙卷风",14), Act("Thinking","原子思考",25), Act("GetAttention","敲屏幕",10),
        Act("GoodBye","骑车告别",15),Act("Writing","写字",19),Act("Searching","望远镜",38),Act("CheckingSomething","戴眼镜",23),
        Act("Hearing_1","听音乐",12), Act("Congratulate","打个勾",13),Act("Save","收进盒子",24),Act("Processing","铲纸片",15),
        Act("Print","叠纸",37),Act("GetArtsy","吊饰",10),Act("Wave","打招呼",5),Act("Greeting","骑车登场",15)
    ]),
    ("神态与待机",[
        Act("IdleSnooze","打盹",31),Act("IdleRopePile","盘成一团",62),Act("IdleHeadScratch","挠头",7),Act("IdleEyeBrowRaise","挑眉",3),
        Act("IdleFingerTap","敲一敲",5),Act("IdleSideToSide","左顾右盼",10),Act("Idle1_1","眨眨眼",2),Act("IdleAtom","原子轨道",21),
        Act("Explain","听你说",3),Act("Alert","戴耳机",10),Act("GetTechy","搞技术",28),Act("GetWizardy","变魔术",11)
    ]),
    ("方向与出入",[
        Act("LookUpRight","看左上",3),Act("LookUp","向上看",3),Act("LookUpLeft","看右上",3),Act("LookRight","向左看",3),
        Act("LookDownRight","看左下",3),Act("LookDown","向下看",3),Act("LookDownLeft","看右下",3),Act("LookLeft","向右看",3),
        Act("GestureRight","指左边",6),Act("GestureLeft","指右边",6),Act("GestureUp","指上面",6),Act("GestureDown","指下面",6),
        Act("Hide","缩小",1),Act("Show","出现",3),Act("RestPose","站好",0)
    ])
]
let acts=sections.flatMap{$0.1}
func titleFor(_ id:String)->String { acts.first{$0.id==id}?.title ?? id }
let featured = ["SendMail","EmptyTrash","IdleSnooze","Searching","GetAttention","GetArtsy","Thinking","CheckingSomething","Greeting","Congratulate","Save","Wave","IdleRopePile","Processing","Print","Hearing_1","Writing"]

final class Archive {
    static let shared = Archive()
    let reels:[String:Reel]
    let sheet:CGImage
    let resources: URL
    private var pics:[Int:CGImage]=[:]
    private var voices:[String:AVAudioPlayer]=[:]
    init(){
        resources=Bundle.main.resourceURL!
        reels=try! JSONDecoder().decode(Catalog.self,from:Data(contentsOf:resources.appendingPathComponent("actions.json"))).animations
        let src=CGImageSourceCreateWithURL(resources.appendingPathComponent("frames.png") as CFURL,nil)!
        sheet=CGImageSourceCreateImageAtIndex(src,0,[kCGImageSourceShouldCacheImmediately:true] as CFDictionary)!
    }
    func image(_ frame:Frame)->CGImage? {
        guard let r=frame.rect else {return nil}
        let k=Int(r.minY)*sheet.width+Int(r.minX)
        if let v=pics[k] {return v}
        let v=sheet.cropping(to:r)
        pics[k]=v
        return v
    }
    func poster(_ act:Act)->CGImage {
        image(reels[act.id]!.frames[act.sample])!
    }
    func prepareSounds() {
        for n in 1...15 {
            if let p=try? AVAudioPlayer(contentsOf:resources.appendingPathComponent("\(n).wav")){
                p.volume = (n==10 || n==11) ? 0.95 : 0.48
                voices[String(n)]=p
            }
        }
    }
    func sound(_ id:String){
        guard let v=voices[id] else {return}
        v.currentTime=0
        v.play()
    }
    func mute(){voices.values.forEach{$0.stop()}}
}

// Each row is a directed graph. Branch weights are percentages, with any
// remainder continuing on the timeline. An exit can lead to a return pose.
struct SequencePlayer {
    let name:String
    let frames:[Frame]
    var i=0, elapsed=0
    var leaving=false
    var manual:Bool
    var limit:Int
    init(_ action:String,manual:Bool=true,limit:Int?=nil) {
        name=action;frames=Archive.shared.reels[action]!.frames
        self.manual=manual
        self.limit=limit ?? (["CheckingSomething","Searching","Writing"].contains(action) ? 8200 :
                ["Idle1_1","IdleSideToSide","IdleFingerTap"].contains(action) ? 4700 :
                action=="IdleSnooze" ? 14200 : action=="IdleRopePile" ? 10000 : 5200)
    }
    var frame:Frame {frames[i]}
    mutating func step(_ dice:Int = Int.random(in:0..<100))->Bool {
        let f=frame
        elapsed += f.displayMS
        if elapsed>=limit {leaving=true}
        var j=i+1
        if leaving {
            // Never re-enter an endless cycle while a new action is waiting.
            if let e=f.exitBranch,e>i {j=e}
            else if let jump=f.branching?.branches.first(where:{$0.weight==100 && $0.frameIndex>i}) {j=jump.frameIndex}
        } else if let menu=f.branching?.branches {
            var roll=dice
            // Explicitly requesting an idle trick bypasses its probability of doing nothing.
            if manual && i==0 && ["IdleAtom","IdleHeadScratch","Greeting","GoodBye"].contains(name) {roll=100}
            for b in menu {
                if roll<b.weight {j=b.frameIndex;break}
                roll-=b.weight
            }
        }
        guard frames.indices.contains(j),elapsed < limit+18000 else {return false}
        i=j;return true
    }
}

final class Projector {
    private var track:SequencePlayer?
    private var timer:Timer?
    private var completion:(()->Void)?
    private var audible=false
    private var pending:(()->Void)?
    private var deadline:TimeInterval=0
    var soundOn=true
    var show:((CGImage?)->Void)?
    var changed:((String)->Void)?
    var current:String {track?.name ?? ""}
    func stop(){
        timer?.invalidate();timer=nil;track=nil;pending=nil;completion=nil
        changed?("");show?(Archive.shared.image(Archive.shared.reels["RestPose"]!.frames[0]))
    }
    func play(_ name:String,manual:Bool=true,limit:Int?=nil,silent:Bool=false,after:(()->Void)?=nil){
        timer?.invalidate();pending=nil
        track=SequencePlayer(name,manual:manual,limit:limit)
        audible = !silent; completion=after;changed?(name)
        deadline=ProcessInfo.processInfo.systemUptime
        present()
    }
    func windDown(then:(()->Void)?=nil){
        guard track != nil else {then?();return}
        track?.leaving=true;pending=then
    }
    private func present(){
        guard let f=track?.frame else {return}
        show?(Archive.shared.image(f))
        if soundOn && audible, let id=f.sound {Archive.shared.sound(id)}
        let now=ProcessInfo.processInfo.systemUptime
        deadline=max(deadline,now-0.018)+Double(f.displayMS)/1000.0
        let event=Timer(timeInterval:max(0.007,deadline-now),repeats:false){[weak self] _ in
            guard let self=self else {return}
            if self.track?.step()==true { self.present() }
            else {
                let follow=self.pending ?? self.completion
                let final=self.current
                self.pending=nil;self.completion=nil;self.track=nil;self.timer=nil
                self.changed?("")
                if let follow=follow {follow()}
                else if final=="Hide" || final=="GoodBye" { self.play("Show",silent:true) }
                else { self.stop() }
            }
        }
        timer=event; RunLoop.main.add(event,forMode:.common)
    }
}

func gaze(_ x:Double,_ y:Double)->String {
    let names=["LookLeft","LookUpLeft","LookUp","LookUpRight","LookRight","LookDownRight","LookDown","LookDownLeft"]
    let index = (Int((atan2(y,x)*4/Double.pi).rounded())+8)%8
    return names[index]
}
