import Foundation

// A trace compares explicit statements on a single topic in one conversation.
// A question never overwrites the last position. Indices are zero-based here.
struct DecisionTrace {
    enum Kind: Int { case changed, scope, kept, reopened }
    let kind: Kind
    let topic: String
    let title: String
    let indices: [Int]

    private struct Position {
        let key: String
        let topic: String
        let value: String?
        let provisional: Bool
        let index: Int
    }

    static func analyze(_ lines:[String]) -> [Self] {
        var positions = [String:Position]()
        var questions = [String:Int]()
        var traces = [Self]()
        for (i,line) in lines.enumerated() {
            for (key, mentions) in Dictionary(grouping:extract(line,index:i),by:\.key) {
                // Mixed alternatives in one message are not two separate decisions.
                let commitments = mentions.filter { $0.value != nil }
                guard Set(commitments.compactMap(\.value)).count <= 1,
                      let current = commitments.last ?? mentions.first else { continue }
                let previous = positions[key]
                guard let after = current.value else {
                    if previous != nil { questions[key] = i }
                    continue
                }
                positions[key] = current
                let inquiry = questions.removeValue(forKey:key)
                guard let previous, let before = previous.value else { continue }
                let topic = current.topic
                let refs = [previous.index] + (inquiry.map { [$0] } ?? []) + [i]
                if before.caseInsensitiveCompare(after) == .orderedSame {
                    if inquiry != nil {
                        traces.append(Self(kind:.kept,topic:topic,title:topic == "AI 回复" && after == "off" ? "重新讨论后，仍只分析用户原话" : "重新讨论后，\(topic)的选择没变",indices:refs))
                    }
                    continue
                }
                let limited = current.provisional || previous.provisional
                let title: String
                switch after {
                case "off": title = limited ? "你暂缓了\(topic)" : "你决定不再采用\(topic)"
                case "on": title = limited ? "你把 \(topic) 重新纳入考虑" : "你决定采用\(topic)"
                default:
                    title = limited ? "\(topic)从 \(before) 调整为先做 \(after)" : "\(topic)从 \(before) 改为 \(after)"
                }
                traces.append(Self(kind:limited ? .scope : .changed,topic:topic,
                                   title:title,indices:refs))
            }
        }
        for (key,i) in questions {
            guard let previous = positions[key] else { continue }
            traces.append(Self(kind:.reopened,topic:previous.topic,title:"你又问起了\(previous.topic)",
                               indices:[previous.index,i]))
        }
        return traces.sorted {
            if $0.indices.last != $1.indices.last { return ($0.indices.last ?? 0) > ($1.indices.last ?? 0) }
            if $0.kind != $1.kind { return $0.kind.rawValue < $1.kind.rawValue }
            return $0.topic < $1.topic
        }
    }

    private static let namedChoice = try! NSRegularExpression(pattern:#"^(?:我决定|我想|我觉得|我们决定|我们|这次|现在|那就)?(?:把)?([\p{Han}a-z0-9]{2,12}?(?:方案|方式|策略|框架|格式|渠道|平台|引擎|工具|颜色|主题|模型|数据库|架构|周期|上限|预算)|数据库|缓存|预算|后端|前端|存储|主题|配色|框架|模型|支付|部署|方案)\s*(?:还是|现在|先|决定|就|最终|是否|要不要)?\s*(?:改为|改成|改用|换成|换用|调整为|选择|采用|使用|定为|选|用|是)\s*([a-z0-9][a-z0-9_+.-]*|[\p{Han}]{1,10})(?:[，,？?]|$)"#,options:.caseInsensitive)
    private static let alternative = try! NSRegularExpression(pattern:#"^(?:我|我们)?(?:决定|现在|最终|还是|先|要不要|是否)?(?:改用|改选|换成|选用|选择|采用|用|选)\s*方案\s*([A-Z0-9一二三四五六七八九十]+)(?:[，,？?]|$)"#,options:.caseInsensitive)
    private static let feature = try! NSRegularExpression(pattern:#"^(?:我|我们)?(?:决定|现在|这次|第一版|首版)?(?:先|暂时|只|暂时先)?(不再支持|不支持|不做|不用|不要|关闭|取消|移除|放弃|保留|支持|开启|启用|恢复|增加|加入|做)([\p{Han}a-z0-9_+-]{2,14})(?:[，,？?]|$)"#,options:.caseInsensitive)
    private static let userOnly = try! NSRegularExpression(pattern:#"只(?:需要)?(?:分析|看|收录|记录)(?:用户|我)(?:自己)?的(?:原话|输入|消息)"#,options:.caseInsensitive)

    static func explicitTopics(in text:String) -> Set<String> {
        Set(extract(text,index:0).filter { $0.value != nil }.map(\.key))
    }

    private static func extract(_ raw:String,index:Int) -> [Position] {
        let text = raw.replacingOccurrences(
            of:#"(?ms)^\s*>[^\n]*|\x60{3}.*?\x60{3}|\x60[^\x60]*\x60|“[^”]*”|「[^」]*」|『[^』]*』|"[^"]*""#,
            with:" ",options:.regularExpression)
        var results = [Position]()
        func capture(_ regex:NSRegularExpression,_ string:String) -> [String]? {
            guard let hit = regex.firstMatch(in:string,range:NSRange(string.startIndex...,in:string)) else { return nil }
            return (1..<hit.numberOfRanges).map { i in
                Range(hit.range(at:i),in:string).map { String(string[$0]) } ?? ""
            }
        }
        for sentence in text.components(separatedBy:CharacterSet(charactersIn:"。；;！!\n")) {
            let s = sentence.trimmingCharacters(in:.whitespacesAndNewlines)
            guard !s.isEmpty, s.count < 600,
                  !["假设","举例","比如","例如","据说","他说","她说","你说过"].contains(where:s.contains),
                  !s.contains("如果") || (s.contains("如果能") && s.contains("最好")) else { continue }
            let compact = s.lowercased().components(separatedBy:.whitespaces).joined()
            let question = ["是否","要不要","是不是","需不需要","吗？","吗?","能否","可不可以","该不该","？","?"].contains(where:compact.contains) || compact.hasSuffix("吗")
            let staged = ["我想","倾向","先","暂","目前","当前","这次","本期","第一版","首版","以后","最好","考虑","优先","主要"].contains(where:compact.contains)
            func note(_ topic:String,_ value:String,temporary:Bool = false) {
                results.append(Position(key:topic.lowercased(),topic:topic,value:question ? nil : value,
                                        provisional:temporary || staged,index:index))
            }
            // Named choices require a shared subject. Never join bare "改成 B" to a guess.
            if let c = capture(namedChoice,s),
               !["还是","或者","或是","不改","不换","不选","不使用","不要","如果"].contains(where:compact.contains) {
                note(c[0],c[1])
            }
            if let c = capture(alternative,s) {
                note("方案",c[0])
            }
            if let c = capture(feature,compact),
               !c[1].contains("还是"), !c[1].contains("或者"), !["移动端","语音输入","ai回复"].contains(c[1]) {
                let negative = ["不再支持","不支持","不做","不用","不要","关闭","取消","移除","放弃"].contains(c[0])
                note(c[1],negative ? "off":"on")
            }

            // Common product scopes expressed with more than one name.
            if compact.contains("ai的回复") || compact.contains("ai回复") || compact.contains("助手回复") {
                if question || ["不需要","不收录","不记录","不用","只看用户","不要","不分析","不再分析","不再记录","不再收录"].contains(where:compact.contains) {
                    note("AI 回复","off")
                } else if ["也收录","也记录","也分析","需要收录","需要记录","需要分析","开始分析","开始记录","开始收录","加入","纳入"].contains(where:compact.contains) {
                    note("AI 回复","on")
                }
            } else if capture(userOnly,compact) != nil {
                note("AI 回复","off")
            }
            if compact.contains("手机") || compact.contains("移动端") || compact.contains("ios") || compact.contains("安卓") {
                if ["不需要","不做","暂缓","先不考虑","不考虑"].contains(where:compact.contains) {
                    note("移动端","off",temporary:true)
                } else if ["能做","想做","先做","支持","开发","要做"].contains(where:compact.contains) && !compact.contains("还是") {
                    note("移动端","on",temporary:true)
                }
            }
            if ["语音","录音","听写"].contains(where:compact.contains) {
                if ["不是主要","不考虑","暂缓","不做","先不","不需要"].contains(where:compact.contains) {
                    note("语音输入","off",temporary:true)
                } else if ["跑通","要做","需要","支持","希望","转写"].contains(where:compact.contains) {
                    note("语音输入","on",temporary:true)
                }
            } else if ["只要考虑文本","只处理文本","只做文字","只收录文字"].contains(where:compact.contains) {
                note("语音输入","off",temporary:true)
            }
            let browsers = ["Chrome","Edge","Firefox","Safari"].filter { compact.contains($0.lowercased()) }
            if !browsers.isEmpty && !["不要","不发布","不只","不考虑"].contains(where:compact.contains) && ((compact.contains("发布") && browsers.count > 1) ||
                ["只做","只发","只上架","只发布"].contains(where:compact.contains)) {
                note("浏览器发布",browsers.joined(separator:"/"),temporary:true)
            }
            for tool in ["Claude","ChatGPT","Codex","DeepSeek","Kimi","豆包","千问","智谱"] where compact.contains(tool.lowercased()) {
                if compact.hasPrefix(tool.lowercased()) || compact.hasPrefix("那"+tool.lowercased()) {
                    if compact.contains("不考虑") || compact.contains("暂缓") { note(tool,"off",temporary:true) }
                }
                if !compact.contains("不支持") && !compact.contains("不要") && (compact.contains("可选择的app") || compact.contains("可选来源") || compact.contains("也需要支持")) {
                    note(tool,"on",temporary:true)
                }
            }
        }
        return results
    }
}

struct DecisionMoment: Identifiable {
    let trace: DecisionTrace
    let entries: [Entry]
    var id: String { trace.topic + ":" + (entries.last?.id ?? "") }

    static func inPeriod(_ period:ReviewPeriod, threads:[CodexConversation]) -> [Self] {
        var moments = [Self]()
        for thread in threads {
            let rows = thread.entries
            for trace in DecisionTrace.analyze(rows.map(\.text)) {
                guard let end = trace.indices.last, rows[end].date >= period.start else { continue }
                moments.append(Self(trace:trace,entries:trace.indices.map { rows[$0] }))
            }
        }
        return moments.sorted {
            if $0.trace.kind != $1.trace.kind { return $0.trace.kind.rawValue < $1.trace.kind.rawValue }
            if $0.entries.last?.time != $1.entries.last?.time { return ($0.entries.last?.time ?? "") > ($1.entries.last?.time ?? "") }
            return $0.trace.topic < $1.trace.topic
        }
    }
}
