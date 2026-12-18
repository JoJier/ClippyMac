import Foundation

struct SavedChat: Codable,Identifiable {
    var schema=1
    let id:UUID
    var mode:Engine
    var updated:Date
    var messages:[Line]
    var title:String {String((messages.first?.body ?? "新对话").replacingOccurrences(of:"\n",with:" ").prefix(50))}
    var turns:[Line] {
        var result=[Line]()
        for i in messages.indices where !messages[i].user && i>0 && messages[i-1].user {
            if LocalChat.action(messages[i-1].body)==nil {
                result += [messages[i-1],messages[i]]
            }
        }
        return Array(result.suffix(8))
    }
}

struct History {
    let folder:URL
    static var local:History {
        let root=FileManager.default.homeDirectoryForCurrentUser
        return History(folder:root.appendingPathComponent("Library/Application Support/ClippyMate/Conversations",isDirectory:true))
    }
    func file(_ id:UUID)->URL { folder.appendingPathComponent(id.uuidString+".json") }
    func save(_ chat:SavedChat) throws {
        guard !chat.messages.isEmpty else{return}
        let fm=FileManager.default
        try fm.createDirectory(at:folder,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let path=file(chat.id)
        let encoder=JSONEncoder()
        encoder.dateEncodingStrategy = .millisecondsSince1970
        try encoder.encode(chat).write(to:path,options:.atomic)
        try fm.setAttributes([.posixPermissions:0o600],ofItemAtPath:path.path)
    }
    func load(_ id:UUID) throws -> SavedChat {
        let decoder=JSONDecoder()
        decoder.dateDecodingStrategy = .millisecondsSince1970
        let chat=try decoder.decode(SavedChat.self,from:Data(contentsOf:file(id)))
        guard chat.schema==1 && chat.id==id else {throw CocoaError(.fileReadCorruptFile)}
        return chat
    }
    func all() throws -> ([SavedChat],Int) {
        guard FileManager.default.fileExists(atPath:folder.path) else{return ([],0)}
        var chats=[SavedChat](),bad=0
        for url in try FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil,options:.skipsHiddenFiles) {
            guard url.pathExtension=="json",let id=UUID(uuidString:url.deletingPathExtension().lastPathComponent) else{continue}
            if let c=try? load(id) {chats.append(c)} else {bad+=1}
        }
        return (chats.sorted{$0.updated>$1.updated},bad)
    }
    func trash(_ id:UUID) throws {
        try FileManager.default.trashItem(at:file(id),resultingItemURL:nil)
    }
}
