import Foundation
@testable import QuotaCore

enum PlanQuotaTests {
    static let suite = TestSuite("本机订阅额度", [
        ("Codex 只返回每周窗口时不虚构 5h", weekly),
        ("按窗口长度及 codex 分组取值", multi),
        ("Antigravity 两组与重置时间", groups),
        ("缓存中的 Claude/GPT 共享组明确标注来源", sharedLabel),
        ("缺失和越界不填满额度", malformed),
        ("失败保留旧时间，关闭独立清除", retention),
        ("只编码额度，丢弃其他字段", privacy),
        ("低额度百分比边界", rounding)
    ])

    static let fixture = Data(#"{"result":{"rateLimits":{"primary":{"windowDurationMins":10080,"usedPercent":48,"resetsAt":12345}}},"account":"PRIVATE_VALUE"}"#.utf8)
    static func weekly() throws {
        let row = try PlanParser.codex(fixture)[0]
        try Expect.equal(row.week?.percent, "52%")
        try Expect.equal(row.week?.reset?.timeIntervalSince1970, 12345)
        try Expect.equal(row.fiveHours, nil)
    }
    static func multi() throws {
        let raw = #"{"result":{"rateLimits":{"primary":{"usedPercent":5,"windowDurationMins":300}},"rateLimitsByLimitId":{"codex":{"primary":{"usedPercent":100,"windowDurationMins":10080},"secondary":{"usedPercent":1,"windowDurationMins":300}}}}}"#
        let row = try PlanParser.codex(Data(raw.utf8))[0]
        try Expect.equal(row.fiveHours?.percent, "99%")
        try Expect.equal(row.week?.percent, "0%")
    }
    static func groups() throws {
        let raw = #"{"command":{"data":{"groups":[{"name":"Gemini Models","buckets":[{"window":"weekly","remaining_fraction":0.806,"reset_time":"2026-12-24T03:27:37.120Z"},{"window":"5h","remaining_fraction":0.7,"reset_time":"2026-12-22T10:57:12Z"}]},{"name":"Claude and GPT models","buckets":[{"window":"weekly","remaining_fraction":1.0}]}]}}}"#
        let rows = try PlanParser.antigravity(Data(raw.utf8))
        try Expect.equal(rows.map(\.id), [.gemini, .claudeGPT])
        try Expect.equal(rows[0].week?.percent,"81%")
        try Expect.equal(rows[0].fiveHours?.percent,"70%")
        try Expect.isTrue(rows[0].week?.reset != nil && rows[0].fiveHours?.reset != nil)
        try Expect.equal(rows[1].week?.reset,nil)
        try Expect.equal(rows[1].fiveHours,nil)
    }
    static func sharedLabel() throws {
        let raw = #"{"rows":[{"id":"codex","updated":1},{"id":"gemini","updated":2},{"id":"claudeGPT","updated":3,"week":{"remaining":0.52}}],"failed":[]}"#
        let snapshot = try JSONDecoder().decode(PlanSnapshot.self, from: Data(raw.utf8))
        try Expect.equal(snapshot.rows.map { $0.id.service }, ["OpenAI", "Antigravity", "Antigravity"])
        try Expect.equal(snapshot.rows.map { $0.id.label }, ["Codex", "Gemini", "Claude/GPT 共享"])
        try Expect.equal(snapshot.rows[2].week?.percent, "52%")
    }
    static func malformed() throws {
        for value in ["-0.2", "1.2", "null"] {
            let raw = #"{"command":{"data":{"groups":[{"name":"Gemini","buckets":[{"window":"weekly","remaining_fraction":\#(value)}]}]}}}"#
            try Expect.isTrue((try? PlanParser.antigravity(Data(raw.utf8))) == nil)
        }
        let bad = #"{"result":{"rateLimits":{"primary":{"usedPercent":40,"windowDurationMins":15}}}}"#
        try Expect.isTrue((try? PlanParser.codex(Data(bad.utf8))) == nil)
    }
    static func retention() throws {
        var snapshot = PlanSnapshot()
        let now = Date(timeIntervalSince1970: 12000)
        snapshot.replace(.codex, with: try PlanParser.codex(fixture, now: now))
        try Expect.isTrue(!snapshot.stale(at: now))
        try Expect.isTrue(snapshot.stale(at: now.addingTimeInterval(346)))
        snapshot.replace(.codex, with: nil)
        try Expect.equal(snapshot.oldest, now)
        try Expect.isTrue(snapshot.stale(at: now))
        snapshot.replace(.codex, with: [])
        try Expect.isTrue(!snapshot.visible)
    }
    static func privacy() throws {
        let snapshot = PlanSnapshot(rows: try PlanParser.codex(fixture))
        let data = try JSONEncoder().encode(snapshot)
        try Expect.isTrue(!String(decoding:data,as:UTF8.self).contains("PRIVATE_VALUE"))
        try Expect.equal(try JSONDecoder().decode(PlanSnapshot.self, from: data), snapshot)
    }
    static func rounding() throws {
        let result = [0.0,0.001,0.999,1.0].map { PlanLimit(remaining:$0, reset:nil).percent }
        try Expect.equal(result, ["0%","<1%",">99%","100%"])
    }
}
