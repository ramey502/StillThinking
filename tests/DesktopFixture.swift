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
        let root = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("Library/Application Support")
        let old = root.appendingPathComponent("Zhiduo")
        let current = root.appendingPathComponent("StillThinking")
        let file = "journal.sqlite"
        let fm = FileManager.default
        let key = Data(repeating: 0xab, count: 32)
        let mode = CommandLine.arguments.last!
        if mode == "--seed" {
            try fm.createDirectory(at:old,withIntermediateDirectories:true)
            _ = try invoke(["op":"start","dir":old.path,"key":String(repeating:"ab",count:32)])
            let item: Object = ["source":"deepseek","role":"user","id":"example","time":"2026-12-12T12:03:24Z","text":"fixture"]
            _ = try invoke(["op":"import","entries":[item]])
            _ = try invoke(["op":"flag","name":"paused","on":true])
            let check = try? invoke(["op":"check-library","dir":old.path,"key":String(repeating:"ab",count:32)])
            precondition(check == nil)
            return
        }
        if mode == "--upgrade" {
            let original = try Data(contentsOf:old.appendingPathComponent(file))
            func attempt(_ existing: Data?, failSave: Bool = false) throws {
                try LibraryMigration.prepare(at:root, read:{ name in
                    name == LibraryMigration.service ? existing : key
                }, save:{ _ in
                    guard failSave else { fatalError("unexpected key replacement") }
                    throw Failure.unavailable
                }, preferences:{ fatalError("preferences before validation") })
            }
            try fm.createDirectory(at:current, withIntermediateDirectories:false)
            do { try attempt(nil); fatalError("conflicting directories") }
            catch Failure.conflictingLibraries {}
            try fm.removeItem(at:current)
            do { try attempt(Data(repeating: 1,count:32)); fatalError("wrong key") }
            catch Failure.unavailable {}
            do { try attempt(nil,failSave:true); fatalError("denied write") }
            catch Failure.unavailable {}
            let unchanged = try Data(contentsOf:old.appendingPathComponent(file))
            precondition(original == unchanged)
            var migrated = false
            var newKey: Data?
            try LibraryMigration.prepare(at:root, read:{ $0 == LibraryMigration.service ? newKey : key },
                save:{ newKey = $0 }, preferences:{ migrated = true })
            precondition(migrated && newKey == key && !fm.fileExists(atPath:old.path))
            print("Legacy library moved after integrity check, conflicts and key failures preserved source")
        } else {
            try LibraryMigration.prepare(at:root, read:{ name in
                precondition(name == LibraryMigration.service)
                return key
            }, save:{ _ in fatalError("unexpected key write") }, preferences:{ fatalError("unexpected migration") })
        }
        if mode == "--upgrade" || mode == "--restart" {
            let result = try invoke(["op":"state"])
            let rows = result["entries"] as! [Object]
            precondition(rows.count == 1 && rows[0]["text"] as? String == "fixture" && result["paused"] as? Bool == true)
            print("Encrypted entries and source settings OK", mode)
            return
        }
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
