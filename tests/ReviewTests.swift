import Foundation

@main
struct ReviewTests {
    static func main() throws {
        let shanghai = TimeZone(identifier:"Asia/Shanghai")!
        func item(_ utc:String, _ text:String, _ kind:String? = nil) -> Entry {
            Entry(id:UUID().uuidString,source:"deepseek",time:utc,text:text,
                  reflection:kind.map { Reflection(kind:$0,note:"I checked the costs") })
        }
        let prior = item("2026-12-06T15:59:59.999Z","prior")
        let monday = item("2026-12-06T16:00:00.000Z","好的。")
        let judged = item("2026-12-07T15:59:59.000Z","好的","checked")
        let tuesday = item("2026-12-07T16:00:00.000Z","不同意")
        let sunday = item("2026-12-13T15:59:59.999Z","我决定再试一周")
        let next = item("2026-12-13T16:00:00.000Z","next")
        let items=[prior,monday,judged,tuesday,sunday,next]
        precondition(item(monday.time,"好的，就这样干吧。").pattern == .brief)
        precondition(item(monday.time,"那就这样干吧").pattern == .brief)
        precondition(item(monday.time,"那就这样干吧，成本我已核对过。").pattern != .brief)
        precondition(item(monday.time,"同意","delegated").pattern == .brief)
        precondition(!Entry(id:"test",source:"journal",time:monday.time,text:"好的",reflection:nil).contributesToReview)
        let week = ReviewPeriod(items,day:tuesday.date,weekly:true,zone:shanghai)
        precondition(week.entries.count==4 && week.days.count==7 && week.previous.count==1)
        precondition(InputReview(week.entries).count(.brief)==2)
        precondition(InputReview(week.entries).expressed==2)
        for id in webIDs {
            let name = webLabels[id]!
            precondition(labels["mac-" + id] == name)
            precondition(labels[id] == name + " 网页版")
        }
        for source in SubmissionApp.allCases {
            precondition(!source.enabled(Snapshot()))
            precondition(!webIDs.contains(source.rawValue) && labels[source.rawValue] == source.title)
            let config = source.config(bridge:"/Applications/Test's App.app/Contents/MacOS/bridge")
            if source == .harness {
                precondition(config.contains("Test''s App.app/Contents/Resources/deepseek-harness.mjs"))
            } else {
                let parsed = try JSONSerialization.jsonObject(with:Data(config.utf8)) as! Object
                let events = parsed["hooks"] as! [String:[Object]]
                let commands = events["UserPromptSubmit"]!.first!["hooks"] as! [Object]
                let command = commands.first!["command"] as! String
                precondition(events.count == 1 && commands.count == 1 && command.hasSuffix("--" + source.rawValue))
                precondition(command.contains("Test'\\''s"))
            }
        }
        precondition(week.sources == ["deepseek"])
        let app = Entry(id:"test",source:"mac-deepseek",time:monday.time,text:"好",reflection:nil)
        let both = ReviewPeriod([app,monday],day:monday.date,weekly:false,zone:shanghai)
        precondition(both.sources == ["mac-deepseek","deepseek"])
        var snapshot = Snapshot()
        precondition(snapshot.approvedSites.isEmpty)
        snapshot.devices = [
            Device(pk:"one",scope:["doubao","unknown"],last:0),
            Device(pk:"two",scope:["deepseek","doubao"],last:0)
        ]
        precondition(snapshot.approvedSites == ["deepseek","doubao"])
        print("App names, web sources, period filters and authorized sites OK")
        let approval = item(monday.time,"太棒了，继续干吧！")
        let revisit = item(tuesday.time,"秘密项目", "revisit")
        let sample = ReviewPeriod([approval,revisit,prior],day:tuesday.date,weekly:true,zone:shanghai)
        precondition(approval.pattern == .brief && InputReview(sample.entries).examples.first?.id == approval.id)
        precondition(item(monday.time,"好的，继续干吧").pattern == .brief)
        precondition(item(monday.time,"好的，继续干吧？").pattern == .question)
        precondition(item(monday.time,"请帮我整理报价").pattern == .request)
        precondition(item(monday.time,"我认为应该缓一周").pattern == .view)
        precondition(item(monday.time,"太棒了，等证据出来再决定").pattern == nil)
        let cues = InputReview([item(monday.time,"好的，继续"),item(tuesday.time,"原话簿测试，先看结果再决定"),
            item(tuesday.time,"原话簿自动接入自检 CX-001"),item(tuesday.time,"我核对了单价，所以同意"),
            Entry(id:"manual",source:"journal",time:monday.time,text:"好的",reflection:nil)])
        let delegated = InputReview([item(monday.time,"你来决定吧"),item(monday.time,"请帮我决定")])
        precondition(delegated.count(.delegate) == 1 && delegated.expressed == 0)
        precondition(delegated.examples.first?.text == "你来决定吧")
        precondition(item(monday.time,"你来决定吗？").pattern == .question)
        precondition(cues.total == 3 && cues.expressed == 2 && cues.count(.brief) == 1)
        precondition(cues.examples.count == 2 && cues.examples.first?.pattern == .check)
        precondition(InputReview([]).total == 0)
        precondition(item(monday.time,"好的，继续，但我的判断是需要延期。").pattern == .view)
        precondition(item(monday.time,"你来安排").pattern == .request)
        precondition(item(monday.time,"不同意").pattern == .view)
        let codex = ["继续","太棒了","请帮我拟稿"].map {
            Entry(id:UUID().uuidString,source:"codex",time:monday.time,text:$0,reflection:nil)
        }
        let mixed = ReviewPeriod(codex + [item(tuesday.time,"好")],day:tuesday.date,weekly:true,zone:shanghai)
        precondition(InputReview(mixed.entries).headline == "4 条消息里，3 条是简短确认")
        precondition(sample.summary.contains("简短确认 1"))
        let request = try WeeklyAnalysis.request(summary:sample.summary,key:"mock-key")
        let payload = String(decoding:request.httpBody!,as:UTF8.self)
        for secret in ["秘密项目","太棒了","mock-key","deepseek","prior","I checked","2026-",revisit.id] {
            precondition(!payload.contains(secret))
        }
        precondition(request.url?.host == "dashscope.aliyuncs.com" && request.httpMethod == "POST")
        precondition(request.value(forHTTPHeaderField:"Authorization") == "Bearer mock-key")
        let object = try JSONSerialization.jsonObject(with:request.httpBody!) as! Object
        let messages = object["messages"] as! [[String:String]]
        precondition(messages.count == 2 && messages.last?["content"] == sample.summary)
        let response = Data(#"{"choices":[{"message":{"content":"你会如何验收？"},"finish_reason":"stop"}]}"#.utf8)
        let result = try WeeklyAnalysis.read(response,status:200)
        precondition(result == "你会如何验收？")
        precondition((try? WeeklyAnalysis.read(response,status:401)) == nil)
        precondition((try? WeeklyAnalysis.read(Data(),status:200)) == nil)
        precondition((try? WeeklyAnalysis.request(summary:"",key:"test\nvalue")) == nil)
        print("Review focus, phrasing, Qwen payload privacy and mock response OK")
        let day = ReviewPeriod(items,day:monday.date,weekly:false,zone:shanghai)
        precondition(day.entries.count==2 && day.previous.count==1)
        let spring = item("2026-03-08T09:00:00.000Z","DST")
        let dst = ReviewPeriod([spring],day:spring.date,weekly:false,zone:TimeZone(identifier:"America/Los_Angeles")!)
        precondition(dst.end.timeIntervalSince(dst.start)==23*3600)
        print("Daily and weekly boundaries, local DST, explicit judgments and short replies OK")
    }
}
