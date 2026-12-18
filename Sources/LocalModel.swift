import Foundation

struct LocalModel {
    let runner: URL
    let model: URL
    static let filename = "Qwen3-0.6B-Q4_K_M.gguf"
    static func discover() -> LocalModel? {
        let fm=FileManager.default
        let app=Bundle.main.bundleURL
        let support=fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/ClippyMate")
        let locations=[app.deletingLastPathComponent(), support]
        let runner=app.appendingPathComponent("Contents/Helpers/ClippyLLM")
        guard fm.isExecutableFile(atPath:runner.path) else {return nil}
        for root in locations {
            let file=root.appendingPathComponent("Models").appendingPathComponent(filename)
            if fm.isReadableFile(atPath:file.path), (try? file.resourceValues(forKeys:[.fileSizeKey]).fileSize)==396705472 {
                return LocalModel(runner:runner,model:file)
            }
        }
        return nil
    }
    static func prompt(_ history:[Line], user:String)->String {
        func turn(_ role:String,_ text:String)->String {
            let safe=text.replacingOccurrences(of:"<|",with:"＜|").replacingOccurrences(of:"|>",with:"|＞")
            return "<|im_start|>"+role+"\n"+safe+"<|im_end|>\n"
        }
        let system="你叫小夹，是一只回形针桌宠。请用简体中文简短回答，语气友善、自然。"
        var context=""
        let prior=Array(history.suffix(8))
        var i=prior.count
        while i>=2 {
            let pair=turn("user",prior[i-2].body)+turn("assistant",prior[i-1].body)
            if pair.utf8.count+context.utf8.count>3500 {break}
            context=pair+context
            i-=2
        }
        return turn("system",system)+context+turn("user",user)+"<|im_start|>assistant\n<think>\n\n</think>\n\n"
    }
}

final class LocalTurn {
    private let process = Process()
    private var stopped=false
    func cancel() {
        stopped=true
        if process.isRunning {process.terminate()}
    }
    func start(_ prompt:String, using engine:LocalModel, callback:@escaping (String?) -> Void) {
        let input=Pipe(), output=Pipe()
        process.executableURL=engine.runner
        process.arguments=[engine.model.path]
        process.standardInput=input
        process.standardOutput=output
        process.standardError=FileHandle.nullDevice
        process.currentDirectoryURL=FileManager.default.temporaryDirectory
        process.environment=["LANG":"en_US.UTF-8","VECLIB_MAXIMUM_THREADS":"4"]
        do {try process.run()} catch {callback(nil);return}
        DispatchQueue.global(qos:.userInitiated).async {
            try? input.fileHandleForWriting.write(contentsOf:Data(prompt.utf8))
            try? input.fileHandleForWriting.close()
        }
        DispatchQueue.global(qos:.userInitiated).async { [self] in
            let data=output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            let reply=String(decoding:data,as:UTF8.self)
                .replacingOccurrences(of:"(?s)<think>.*?(?:</think>|$)",with:"",options:.regularExpression)
                .trimmingCharacters(in:.whitespacesAndNewlines)
            let result=process.terminationStatus==0 && !reply.isEmpty ? reply:nil
            DispatchQueue.main.async {if !self.stopped {callback(result)}}
        }
    }
}
