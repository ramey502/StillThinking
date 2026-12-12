// Test process with a disposable directory. Never linked into the app.
import Foundation
@main struct Fixture {
    static func main() throws {
        var history = SentTransition()
        precondition(history.update(length:0,bubbles:[1]) == nil)
        precondition(history.update(length:6,bubbles:[1]) == nil)
        precondition(history.update(length:0,bubbles:[1]) == nil)
        precondition(history.update(length:0,bubbles:[1,2]) == 6)
        precondition(history.update(length:0,bubbles:[1,2]) == nil)
        precondition(history.update(length:3,bubbles:[1,2]) == nil)
        precondition(history.update(length:0,bubbles:[3,4]) == nil)
        precondition(history.update(length:0,bubbles:[1,2,3],now: Date.now.addingTimeInterval(5)) == nil)
        let dir = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("Library/Application Support/Zhiduo")
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        _ = try invoke(["op":"start","dir":dir.path,"key":String(repeating:"ab",count:32)])
        while let line = readLine() {
            let request = try JSONSerialization.jsonObject(with:Data(line.utf8)) as! Object
            let result = try invoke(request)
            let data = try JSONSerialization.data(withJSONObject:result)
            if request["op"] as? String == "state" { _ = try JSONDecoder().decode(Snapshot.self,from:data) }
            print(String(decoding:data,as:UTF8.self))
            fflush(stdout)
        }
    }
}
