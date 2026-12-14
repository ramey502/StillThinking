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
        let four = week.fourWeeks(items + [item(tuesday.time,"原话簿自动接入自检 CX-444")])
        precondition(four.count == 4 && four.map { $0.review.total } == [0,0,1,4])
        precondition(four.first?.ratio(.brief) == nil && four[2].ratio(.brief) == 0)
        precondition(four[3].ratio(.expressed) == 0.5 && four[3].ratio(.brief) == 0.5)
        precondition(four.last?.end == week.end)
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
        let keyA = String(repeating:"a",count:64)
        let keyB = String(repeating:"b",count:64)
        func coded(_ label:String, _ ts:String, _ key:String? = keyA, source:String = "codex") -> Entry {
            Entry(id:UUID().uuidString,source:source,time:ts,text:label,
                  reflection:Reflection(kind:"checked",note:"not-a-prompt"), conversation:key)
        }
        func signal(_ line:String) -> CheckSignal? {
            CheckSignal.detect(in:MessageCues(line).line)
        }
        for s in ["你来确认原话簿能不能收到","请你测试登录","先核对金额","然后用真实数据来验证一下","验收标准是无重复记录"] {
            precondition(signal(s) == .request, s)
        }
        for s in ["我会再检查","我准备亲自核对","我来验证一下","我稍后测试"] {
            precondition(signal(s) == .plan, s)
        }
        for s in ["我核对了两笔退款","我刚刚测试过了","我已经检查了，还是有问题","我自己实测了","I checked the invoice"] {
            precondition(signal(s) == .reported, s)
        }
        for s in ["我还没有核对","同事说“我测试过了”","「我检查过了」","我核对了吗？","如果我测试过","等我测试完",
                  "你帮我检查了","我并没有确认过","你来确定颜色","不用再测试","还要我核对吗","好的，继续","别人说我核对了"] {
            precondition(signal(s) == nil,s)
        }
        let localRequest = LocalReview(lines:["请先核对金额","好的，继续。"])
        precondition(localRequest.verification?.evidence == [1,2] && localRequest.report.unknown.contains("尚未"))
        let localResult = LocalReview(lines:["请先核对金额","好的，继续。","我核对了，金额不一致"])
        precondition(localResult.verification?.evidence == [1,3] && localResult.report.unknown.contains("不能"))
        let localPlan = LocalReview(lines:["请先核对金额","我来检查"])
        precondition(localPlan.verification?.evidence == [2] && localPlan.report.unknown.contains("计划"))
        let mixedReply = LocalReview(lines:["我认为先验收","同意，那是否还要看退款？"])
        precondition(mixedReply.report.findings.first?.evidence == [2])
        let two = LocalReview(lines:["我认为先验收","好的"])
        precondition(two.report.findings.first?.evidence == [1,2])
        let askCheck = coded("请先核对金额",prior.time)
        let inOtherThread = coded("我检查了",monday.time,keyB)
        let oldCheck = coded("我检查了",monday.time,nil)
        let wrongDay = coded("我测试过了",next.time)
        let noJoin = [askCheck,inOtherThread,oldCheck,wrongDay,coded("另一个问题",monday.time)]
        let when = ReviewPeriod(noJoin,day:monday.date,weekly:false,zone:shanghai)
        precondition(CheckExample.latest(in:when,all:noJoin) == nil)
        let selfCheck = coded("我亲自核对过，两笔金额不同",monday.time)
        let withCheck = [askCheck,selfCheck,inOtherThread,oldCheck,wrongDay]
        let checkDay = ReviewPeriod(withCheck,day:monday.date,weekly:false,zone:shanghai)
        precondition(CheckExample.latest(in:checkDay,all:withCheck)?.examples.map(\.id) == [askCheck.id,selfCheck.id])
        print("Offline evidence distinguishes requests, plans, self-reports and uncertainty across days and threads")
        func traces(_ lines:[String]) -> [DecisionTrace] { DecisionTrace.analyze(lines) }
        let switchFormat = traces(["导出格式用 PDF，便于发送。","继续。","导出格式改为 Excel，因为还要编辑。"])
        precondition(switchFormat.count == 1 && switchFormat[0].kind == .changed)
        precondition(switchFormat[0].title == "导出格式从 PDF 改为 Excel" && switchFormat[0].indices == [0,2])
        let picked = traces(["我选择方案A","改选方案B","我决定改选方案A"])
        precondition(picked.count == 2 && picked.first?.indices == [1,2])
        let parked = traces(["支持批量导出","暂时不做批量导出"])
        precondition(parked.first?.kind == .scope)
        let renewed = traces(["我决定保留搜索","取消搜索","恢复搜索"])
        precondition(renewed.count == 2)
        let considered = traces(["我选择方案A","要不要选方案B？"])
        precondition(considered.first?.kind == .reopened)
        let reaffirm = traces(["我选择方案A","要不要选方案B？","还是选方案A"])
        precondition(reaffirm.count == 1 && reaffirm.first?.kind == .kept && reaffirm[0].indices == [0,1,2])
        for ignored in ["改成B","请比较方案B和A","选方案A","选方案a","如果改选方案B","不要选方案B","你说过选方案B","比如选方案B","“改选方案B”","> 改选方案B","选方案B或者方案C","同意，继续。"] {
            precondition(traces(["选方案A",ignored]).isEmpty,ignored)
        }
        let dateA = coded("导出格式用 PDF",prior.time)
        let dateB = coded("导出格式改为 Excel",monday.time)
        let badRows = [dateA,coded("导出格式改为 CSV",monday.time,keyB),coded("导出格式改为 XML",monday.time,nil),
                       coded("导出格式改为 XLS",monday.time,keyA,source:"mac-deepseek"),coded("导出格式改为 CSV",next.time)]
        func onDay(_ day:Date,_ rows:[Entry]) -> [DecisionMoment] {
            let p = ReviewPeriod(rows,day:day,weekly:false,zone:shanghai)
            return DecisionMoment.inPeriod(p,threads:CodexConversation.active(in:p,all:rows))
        }
        precondition(onDay(monday.date,badRows).isEmpty)
        let mixedDays = badRows + [dateB,coded("继续",tuesday.time)]
        precondition(onDay(prior.date,mixedDays).isEmpty && onDay(tuesday.date,mixedDays).isEmpty)
        precondition(onDay(monday.date,mixedDays).first?.entries.map(\.id) == [dateA.id,dateB.id])
        let crossed = LocalReview(lines:["选方案A","是否选方案B？","改选方案B"])
        precondition(crossed.report.findings.first?.evidence == [1,2,3])
        print("Decision changes, temporary scope, open questions, reaffirmations, cross-day attribution and isolation OK")
        func basis(_ text:String) -> [DecisionBasis] { DecisionBasis.extract(text) }
        let why = basis("同意，因为库存只能保留两天。")
        precondition(why.first?.kind == .reason && why.first?.excerpt == "库存只能保留两天")
        precondition(basis("因为可以离线，所以我选择方案A。").first?.decision == "我选择方案A")
        precondition(basis("我选方案A，为什么？因为排期更短。").first?.excerpt == "排期更短")
        precondition(basis("我倾向分批发货。因为目前缺货。").first?.excerpt == "目前缺货")
        precondition(basis("我选择方案B。我的理由是保留原始数据。").first?.excerpt == "保留原始数据")
        precondition(basis("我选择方案A是因为支持离线使用。").first?.excerpt == "支持离线使用")
        precondition(basis("我选择方案A不是因为价格低。").isEmpty)
        let agreed = basis("同意，但前提是离线可用，验收标准是断网后仍能保存。")
        precondition(agreed.map(\.kind) == [.condition,.criterion])
        precondition(agreed.map(\.excerpt) == ["离线可用","断网后仍能保存"])
        precondition(basis("通过回归测试才能上线").first?.kind == .condition)
        precondition(basis("重启后没有重复记录才算通过").first?.kind == .criterion)
        for ignored in ["好的，继续","同意","因为更快","你同意，因为更便宜","我选A，不是因为更快",
                        "我选方案A，因为更便宜吗？","如果我选A，因为成本低","你建议我选A，因为便宜",
                        "同事说我选A，因为便宜","同意，因为「便宜」","“同意，因为便宜”",
                        "> 同意，因为更快","\u{60}\u{60}\u{60}\n同意，因为更快\n\u{60}\u{60}\u{60}",
                        "他选择A，因为便宜","前提是什么？","验收标准是未知","同意。我还在想。因为便宜。"] {
            precondition(basis(ignored).isEmpty,ignored)
        }
        let noReason = LocalReview(lines:["我选择方案A，因为交付更快。","同意"])
        precondition(noReason.report.findings.first?.evidence == [1] && noReason.report.unknown.contains("无法判断"))
        let withBasis = coded("导出格式改为 Excel，因为需复核金额。",monday.time)
        func focus(_ rows:[Entry]) -> [DailyFocus] {
            let p = ReviewPeriod(rows,day:monday.date,weekly:false,zone:shanghai)
            return DailyFocus.all(in:p,moments:onDay(monday.date,rows))
        }
        let revised = focus([dateA,withBasis])
        precondition(revised.count == 1 && revised[0].detail.contains("需复核金额"))
        precondition(revised[0].entries.map(\.id) == [dateA.id,withBasis.id])
        let unrelated = focus([dateA,coded("导出格式改为 Excel。数据库改为 SQLite，因为便于部署。",monday.time)])
        precondition(unrelated.count == 2 && !unrelated[0].detail.contains("部署") && unrelated[1].detail.contains("便于部署"))
        let single = coded("同意，前提是离线可用",monday.time,nil)
        precondition(focus([single]).first?.entries.map(\.id) == [single.id])
        precondition(focus([coded(single.text,prior.time),coded("同意",monday.time),
                            coded(single.text,next.time),coded(single.text,monday.time,keyB,source:"mac-deepseek")]).isEmpty)
        print("Explicit rationale, conditions, criteria, quotes, unsupported inferences and attribution OK")
        func digest(_ rows:[Entry],_ date:Date = monday.date,_ weekly:Bool = true) -> ReviewDigest {
            let p = ReviewPeriod(rows,day:date,weekly:weekly,zone:shanghai)
            return ReviewDigest(period:p,threads:CodexConversation.active(in:p,all:rows))
        }
        let bounded = coded("你来定，前提是不能超过 500 元。",tuesday.time)
        let selfReported = item(sunday.time,"我核对了三笔退款，金额不符。")
        let checkRequest = coded("请你检查导出文件。",sunday.time)
        let dailyRows = [dateA,withBasis,bounded,selfReported,checkRequest,coded("继续。",tuesday.time),
                         coded("原话簿自动接入自检 CX-1",sunday.time),coded("我决定取消",next.time)]
        let weeklyDigest = digest(dailyRows)
        precondition(weeklyDigest.review.total == 5 && weeklyDigest.days.map(\.count) == [1,2,2])
        precondition(weeklyDigest.guided == 1 && weeklyDigest.changes == 1 && weeklyDigest.reported == 1)
        precondition(weeklyDigest.days.first?.highlights.first?.entries.map(\.id) == [dateA.id,withBasis.id])
        precondition(weeklyDigest.days[1].highlights.count == 1 && weeklyDigest.days[1].highlights[0].detail.contains("500"))
        precondition(weeklyDigest.days[2].highlights.first?.entries.first?.id == selfReported.id)
        for day in weeklyDigest.days {
            let dayDigest = digest(dailyRows,day.date,false)
            precondition(dayDigest.review.total == day.count)
            precondition(day.highlights.allSatisfy { target in dayDigest.highlights.contains { $0.id == target.id } })
        }
        let noEvidence = digest([coded("同意",monday.time),coded("我觉得可以继续。",monday.time)])
        precondition(digest([coded("好的，我认为可以继续原来的计划",sunday.time)]).highlights.isEmpty)
        precondition(digest([coded("我决定选方案A。我觉得可以继续。",sunday.time)]).highlights.count == 1)
        precondition(noEvidence.highlights.isEmpty && noEvidence.changes == 0 && noEvidence.guided == 0)
        precondition(digest([coded("同意",prior.time),coded("同意",next.time)]).days.isEmpty)
        let checksOnly = digest([checkRequest,coded("我会自己检查。",tuesday.time),coded("好的",sunday.time)])
        precondition(checksOnly.reported == 0 && checksOnly.guided == 0)
        let distinct = digest([coded("我选择方案A",prior.time),coded("我选择方案B",monday.time,keyB)])
        precondition(distinct.changes == 0)
        let weekScope = digest([coded("支持批量导出",prior.time),coded("暂时不做批量导出",monday.time)])
        precondition(weekScope.changes == 0 && weekScope.adjustments == 1)
        let evidenceOnly = digest([coded("你来定吧",monday.time),coded("前提是支持离线使用",tuesday.time)])
        precondition(evidenceOnly.guided == 0 && evidenceOnly.reported == 0)
        let inQuestion = digest([coded("我选择方案A",prior.time),coded("是否选方案B？",monday.time)])
        precondition(inQuestion.changes == 0 && inQuestion.headline.contains("又问起"))
        precondition(digest([coded("> 你来决定，前提是不收钱",monday.time)]).highlights.isEmpty)
        print("Weekly digest, day links, cross-week evidence, guarded delegation and reported checks OK")
        let root = coded("我认为先验收",prior.time)
        let hidden = coded("不发送的内容",monday.time)
        let tail = coded("同意，但先核对",monday.time)
        let sampleRows = [root,hidden,tail,coded("越界",next.time),coded("旧数据",monday.time,nil),
                          coded("另一个会话",monday.time,keyB),coded("不同来源",monday.time,keyA,source:"workbuddy"),
                          coded("原话簿自动接入自检 CX-1",tuesday.time)]
        let active = CodexConversation.active(in:ReviewPeriod(sampleRows,day:monday.date,weekly:true,zone:shanghai),all:sampleRows)
        precondition(active.count == 1 && active[0].entries.map(\.id) == [root.id,hidden.id,tail.id])
        let input = try SemanticInput(active[0],excluding:[hidden.id])
        precondition(input.lines == [root.text,tail.text])
        let requestBody = try input.request(key:"test-only-key")
        let decoded = try JSONSerialization.jsonObject(with:requestBody.httpBody!) as! Object
        let wire = (decoded["messages"] as! [[String:String]])[1]["content"]!
        let rows = try JSONSerialization.jsonObject(with:Data(wire.utf8)) as! [Object]
        precondition(rows.count == 2 && rows[0]["n"] as? Int == 1 && rows[1]["n"] as? Int == 2)
        precondition(rows.map { $0["text"] as! String } == input.lines && rows.allSatisfy { $0.count == 2 })
        for value in ["not-a-prompt","test-only-key",root.id,keyA,"codex","2026-","不发送的内容"] {
            precondition(!String(decoding:requestBody.httpBody!,as:UTF8.self).contains(value))
        }
        let valid = #"{"findings":[{"observation":"提出条件","evidence":[1,2]}],"unknown":"是否落实"}"#
        let semantic = try input.parse(valid)
        precondition(semantic.findings[0].evidence == [1,2])
        for list in ["[0]","[3]","[2,2]","[]","[-1]"] {
            precondition((try? input.parse(valid.replacingOccurrences(of:"[1,2]",with:list))) == nil)
        }
        precondition((try? SemanticInput(active[0],excluding:[hidden.id,root.id])) == nil)
        precondition((try? SemanticInput(.init(id:keyA,entries:[root,coded("串话",monday.time,keyB)]))) == nil)
        precondition((try? SemanticInput(.init(id:keyA,entries:[root,coded(String(repeating:"字",count:6000),monday.time)]))) == nil)
        let limited = try SemanticInput(.init(id:keyA,entries:(0..<14).map { coded(String($0),monday.time) }))
        precondition(limited.lines.count == 12 && limited.lines.first == "2")
        print("Codex grouping across dates, selection privacy, turn order, context limits and evidence checks OK")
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
        precondition(delegated.count(.delegate) == 2 && delegated.expressed == 0)
        precondition(delegated.examples.first?.text == "你来决定吧")
        precondition(item(monday.time,"你来决定吗？").pattern == .question)
        for text in ["不要你来决定","你来定义接口","你来定位问题","我说的是「你来决定」这句话","“你来决定”","你来决定吗","你来决定？","示例，\u{0060}你来决定\u{0060}"] {
            precondition(item(monday.time,text).pattern != .delegate, text)
        }
        let task = item(monday.time,"我核对过两次退款，金额都对。按这个执行。")
        let choice = item(monday.time,"你来决定吧，前提是每月不超过 500 元。")
        let review = InputReview([choice,task,approval])
        precondition(review.total == 3 && review.expressed == 2)
        precondition(review.count(.check) == 1 && review.count(.delegate) == 1)
        precondition(Wording.allCases.map(review.count).reduce(0,+) == 3)
        precondition(review.examples.map(\.id) == [task.id,choice.id])
        precondition(review.headline.contains("交给 AI 选"))
        precondition(InputReview([choice]).headline.contains("让 AI 来选"))
        precondition(InputReview([task]).headline.contains("请 AI 执行"))
        precondition(InputReview([item(monday.time,"我觉得名字要让人看出用途。你可以继续。")]).headline.contains("请 AI 执行"))
        precondition(!review.tally.contains("退款") && !review.tally.contains("500"))
        snapshot.entries = [task,item(tuesday.time,"主见复测 DS-4818"),app]
        precondition(snapshot.latestMessage(for:"deepseek")?.entry.date == task.date)
        precondition(snapshot.latestMessage(for:"codex") == nil)
        precondition(snapshot.latestMessage(for:"deepseek")?.received == nil)
        snapshot.entries.append(item(sunday.time,"稍后导入的历史"))
        let receipt = try JSONSerialization.data(withJSONObject:["deepseek":[task.id,1797158953] as [Any]])
        snapshot.receipts = try JSONDecoder().decode([String:DeliveryReceipt].self,from:receipt)
        precondition(snapshot.latestMessage(for:"deepseek")?.entry.id == task.id)
        precondition(snapshot.latestMessage(for:"deepseek")?.received?.timeIntervalSince1970 == 1797158953)
        precondition(snapshot.latestMessage(for:"mac-deepseek")?.received == nil)
        snapshot.entries.removeAll { $0.id == task.id }
        precondition(snapshot.latestMessage(for:"deepseek")?.received == nil)
        snapshot.entries = [Entry(id:"mock",source:"codex",time:monday.time,text:"原话簿自动接入自检 CX-2",reflection:nil)]
        precondition(snapshot.latestMessage(for:"codex") == nil)
        print("Choice and execution, mixed cues, quote handling and per-source timestamps OK")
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
        let springWeek = ReviewPeriod([spring],day:spring.date,weekly:true,zone:TimeZone(identifier:"America/Los_Angeles")!)
        let local = springWeek.fourWeeks([spring])
        precondition(local[3].end.timeIntervalSince(local[3].start) == 167 * 3600)
        precondition(local[3].review.total == 1)
        print("Four local weeks, no-data vs zero, DST and receipt identity OK")
        precondition(dst.end.timeIntervalSince(dst.start)==23*3600)
        print("Daily and weekly boundaries, local DST, explicit judgments and short replies OK")
    }
}
