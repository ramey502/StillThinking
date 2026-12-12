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
        precondition(item(monday.time,"好的，就这样干吧。").isShortApproval)
        precondition(item(monday.time,"那就这样干吧").isShortApproval)
        precondition(!item(monday.time,"那就这样干吧，成本我已核对过。").isShortApproval)
        precondition(!item(monday.time,"同意","delegated").isShortApproval)
        precondition(!Entry(id:"test",source:"journal",time:monday.time,text:"好的",reflection:nil).isShortApproval)
        let week = ReviewPeriod(items,day:tuesday.date,weekly:true,zone:shanghai)
        precondition(week.entries.count==4 && week.days.count==7 && week.previous.count==1)
        precondition(week.approvals.map(\.id)==[monday.id])
        precondition(week.marked==1 && week.count(.checked)==1 && week.reasons.count==1)
        let day = ReviewPeriod(items,day:monday.date,weekly:false,zone:shanghai)
        precondition(day.entries.count==2 && day.previous.count==1)
        let spring = item("2026-03-08T09:00:00.000Z","DST")
        let dst = ReviewPeriod([spring],day:spring.date,weekly:false,zone:TimeZone(identifier:"America/Los_Angeles")!)
        precondition(dst.end.timeIntervalSince(dst.start)==23*3600)
        print("Daily and weekly boundaries, local DST, explicit judgments and short replies OK")
    }
}
