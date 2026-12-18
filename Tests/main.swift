import AppKit
import AVFoundation
import ImageIO
import SwiftUI
setbuf(stdout, nil)
let store=Archive.shared
let cost=store.reels.values.reduce(0){$0+$1.frames.count}
let xy=Set(store.reels.values.flatMap{$0.frames.compactMap{$0.images?.first}})
print("actions",store.reels.count,"entries",cost,"tiles",xy.count)
precondition(Set(acts.map{$0.id})==Set(store.reels.keys))
precondition(acts.count==43 && cost==1233 && xy.count==902)
for act in acts {
    let f=store.reels[act.id]!.frames
    precondition(f.indices.contains(act.sample) && store.image(f[act.sample]) != nil,act.id)
    for s in f {
        if let i=s.rect {
            precondition(CGRect(x:0,y:0,width:store.sheet.width,height:store.sheet.height).contains(i))
            precondition(store.image(s)?.width==124)
        }
        precondition(s.displayMS>0 && (s.duration>0 || (act.id=="IdleSideToSide" && s.duration==0)))
        if let e=s.exitBranch{precondition(f.indices.contains(e))}
        if let b=s.branching { for c in b.branches {precondition(f.indices.contains(c.frameIndex))} }
    }
    for pass in 0..<160 {
        var p=SequencePlayer(act.id,manual:pass%2==0);var steps=0
        repeat {
            steps+=1
            if pass<10 && steps==pass {p.leaving=true}
            precondition(steps<500)
        }while p.step()
        precondition(p.elapsed < p.limit+18000)
    }
}
for i in 1...15 {
    let file=try! AVAudioFile(forReading:store.resources.appendingPathComponent("\(i).wav"))
    let buf=AVAudioPCMBuffer(pcmFormat:file.processingFormat,frameCapacity:AVAudioFrameCount(max(8192,file.length)))!
    try! file.read(into:buf)
    precondition(buf.frameLength>0)
}
print("OK 6880 graph traversals, 15 decoded clips")
var l=LocalChat()
let _=l.reply("叫我老王")
precondition(l.reply("我叫什么").0.contains("老王"))
for (t,key) in [("折纸飞机","SendMail"),("望远镜","Searching"),("龙卷风","EmptyTrash"),("眨眼","Idle1_1"),("敲屏幕","GetAttention"),("骑车","Greeting"),("来个随机动作","*")] {
    let got=LocalChat.action(t)
    precondition(got != nil && (key=="*" || key==got),t)
}
precondition(gaze(-30,0)=="LookRight" && gaze(30,-30)=="LookDownLeft")
for frame in [NSRect(x:0,y:0,width:1440,height:820),NSRect(x:-1920,y:20,width:1920,height:1040),NSRect(x:0,y:22,width:1024,height:720)] {
    for width in [124.0,186.0,248.0,310.0] {
        for x in [frame.minX,frame.midX,frame.maxX-width] {
            for y in [frame.minY,frame.midY,frame.maxY-width*0.75] {
                let f=NSRect(x:x,y:y,width:width,height:width*0.75)
                let (b,_,_)=layoutBubble(f,frame);precondition(frame.contains(b))
            }
        }
    }
}
print("OK local conversation, aliases, gaze, 108 layouts")
func surfaceImage(_ size:Int,_ h:Int,_ draw:(CGContext)->Void)->CGImage{
    let c=CGContext(data:nil,width:size,height:h,bitsPerComponent:8,bytesPerRow:0,space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
    draw(c);return c.makeImage()!
}
func url(_ name:String)->URL {URL(fileURLWithPath:FileManager.default.currentDirectoryPath).appendingPathComponent(name)}
func save(_ g:CGImage,_ name:String){
    let dest=CGImageDestinationCreateWithURL(url(name) as CFURL,"public.png" as CFString,1,nil)!
    CGImageDestinationAddImage(dest,g,nil);precondition(CGImageDestinationFinalize(dest))
}
try! FileManager.default.createDirectory(at:url("Clippy.iconset"),withIntermediateDirectories:true)
for sz in [16,32,128,256,512] {
    for retina in [1,2] {
        let n=sz*retina
        let icon=surfaceImage(n,n){c in
            c.scaleBy(x:CGFloat(n)/512,y:CGFloat(n)/512)
            let rect=CGRect(x:48,y:48,width:416,height:416)
            let box=CGPath(roundedRect:rect,cornerWidth:94,cornerHeight:94,transform:nil)
            c.saveGState();c.setShadow(offset:.init(width:0,height:-8),blur:10,color:CGColor(gray:0,alpha:0.30))
            c.setFillColor(CGColor(red:1,green:1,blue:0.95,alpha:1));c.addPath(box);c.fillPath();c.restoreGState()
            c.addPath(box);c.clip()
            let gradient=CGGradient(colorsSpace:CGColorSpaceCreateDeviceRGB(),colors:[CGColor(red:1,green:1,blue:0.94,alpha:1),CGColor(red:1,green:0.92,blue:0.52,alpha:1)] as CFArray,locations:[0,1])!
            c.drawLinearGradient(gradient,start:CGPoint(x:0,y:460),end:CGPoint(x:0,y:45),options:[.drawsBeforeStartLocation,.drawsAfterEndLocation])
            c.interpolationQuality = .high
            c.draw(store.image(store.reels["RestPose"]!.frames[0])!,in:CGRect(x:6,y:68,width:500,height:375))
        }
        save(icon,"Clippy.iconset/icon_\(sz)x\(sz)\(retina==2 ? "@2x":"").png")
    }
}
let gif=CGImageDestinationCreateWithURL(url("Clippy.gif") as CFURL,"com.compuserve.gif" as CFString,0,nil)!
CGImageDestinationSetProperties(gif,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFLoopCount:0]] as CFDictionary)
func take(_ key:String,limit:Int?=nil) {
    var p=SequencePlayer(key,limit:limit)
    repeat{
        let fr=p.frame
        autoreleasepool {
            let im=surfaceImage(248,186){c in
                c.setFillColor(CGColor(red:0,green:0.50,blue:0.50,alpha:1));c.fill(CGRect(x:0,y:0,width:248,height:186))
                c.interpolationQuality = .none
                if let pic=store.image(fr){c.draw(pic,in:CGRect(x:0,y:0,width:248,height:186))}
            }
            let delay=Double(fr.duration)/1000
            CGImageDestinationAddImage(gif,im,[kCGImagePropertyGIFDictionary:[kCGImagePropertyGIFDelayTime:delay,kCGImagePropertyGIFUnclampedDelayTime:delay]] as CFDictionary)
        }
    }while p.step(76)
}
take("GetAttention");take("Thinking",limit:3200);take("SendMail");take("EmptyTrash");take("Congratulate")
precondition(CGImageDestinationFinalize(gif))
print("GIF OK")

// End-to-end transport test against a local stand-in. No external model call.
let script=url("reply-test")
let payload=transcript([Line(true,"测试中文、多行和引号\"。\n这一行只作为数据。")])
try! Data("#!/bin/sh\ncat\n".utf8).write(to:script)
try! FileManager.default.setAttributes([.posixPermissions:0o700], ofItemAtPath:script.path)
let mock=CloudJob()
var success=false
mock.start(payload,using:script.path){msg in
    success = msg?.contains(payload)==true && msg?.contains("Clippy")==true
}
let end=Date().addingTimeInterval(4)
while !success && end>Date() { RunLoop.main.run(until:Date().addingTimeInterval(0.05)) }
try? FileManager.default.removeItem(at:script)
precondition(success)
print("OK mock request, UTF-8 and return path")
