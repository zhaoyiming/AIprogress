import Foundation

/// Only normalized quota numbers are shared. CLI responses and account information
/// never go into either the provider credential store or the widget timeline.
enum PlanSource: String, CaseIterable, Codable, Sendable {
    case codex, antigravity
    var label: String { self == .codex ? "OpenAI Codex" : "Google Antigravity" }
    var preference: String { "plans.enabled.\(rawValue)" }
}

enum PlanGroup: String, Codable, CaseIterable, Sendable {
    case codex, gemini, claudeGPT
    var source: PlanSource { self == .codex ? .codex : .antigravity }
    var service: String { source == .codex ? "OpenAI" : "Antigravity" }
    var label: String {
        switch self {
        case .codex: return "Codex"
        case .gemini: return "Gemini"
        case .claudeGPT: return "Claude/GPT 共享"
        }
    }
}

struct PlanLimit: Codable, Equatable, Sendable {
    let remaining: Double
    let reset: Date?
    var percent: String {
        if remaining > 0 && remaining < 0.01 { return "<1%" }
        if remaining > 0.99 && remaining < 1 { return ">99%" }
        return "\(Int((remaining * 100).rounded()))%"
    }
}

struct PlanRow: Codable, Equatable, Identifiable, Sendable {
    let id: PlanGroup
    let fiveHours: PlanLimit?
    let week: PlanLimit?
    let updated: Date
}

struct PlanSnapshot: Codable, Equatable, Sendable {
    var rows: [PlanRow] = []
    var failed: Set<PlanSource> = []
    var visible: Bool { !rows.isEmpty || !failed.isEmpty }
    var oldest: Date? { rows.map(\.updated).min() }
    func stale(at now: Date) -> Bool {
        !failed.isEmpty || oldest.map { now.timeIntervalSince($0) > 15 * 60 } == true ||
            rows.contains { row in
                [row.fiveHours, row.week].contains { ($0?.reset ?? .distantFuture) <= now }
            }
    }
    mutating func replace(_ source: PlanSource, with values: [PlanRow]?) {
        guard let values else {
            failed.insert(source) // Keep last good values and their original timestamps.
            return
        }
        failed.remove(source)
        rows.removeAll { $0.id.source == source }
        rows.append(contentsOf: values.filter { $0.id.source == source })
        rows.sort { PlanGroup.allCases.firstIndex(of: $0.id)! < PlanGroup.allCases.firstIndex(of: $1.id)! }
    }

    private static var url: URL? { SharedStore.containerURL?.appendingPathComponent("plans-v1.json") }
    static var requestURL: URL? { SharedStore.containerURL?.appendingPathComponent("plans-refresh") }
    static func load() -> PlanSnapshot {
        guard let url, let data = try? Data(contentsOf: url),
              let snapshot = try? JSONDecoder().decode(Self.self, from: data) else { return .init() }
        return snapshot
    }
    func save() throws {
        guard let url = Self.url else { throw CocoaError(.fileWriteUnknown) }
        try JSONEncoder().encode(self).write(to: url, options: .atomic)
    }
}

enum PlanParser {
    enum Failure: Error { case missing, response, timeout, unavailable }

    private struct CodexReply: Decodable {
        struct Window: Decodable {
            let usedPercent: Double
            let windowDurationMins: Int?
            let resetsAt: Double?
        }
        struct Bucket: Decodable {
            let limitId: String?
            let primary: Window?
            let secondary: Window?
        }
        struct Limits: Decodable {
            let rateLimits: Bucket?
            let rateLimitsByLimitId: [String: Bucket]?
        }
        let result: Limits
    }
    static func codex(_ data: Data, now: Date = Date()) throws -> [PlanRow] {
        let limits = try JSONDecoder().decode(CodexReply.self, from: data).result
        guard let bucket = limits.rateLimitsByLimitId?["codex"] ?? limits.rateLimits,
              bucket.limitId == nil || bucket.limitId == "codex" else { throw Failure.response }
        var five, weekly: PlanLimit?
        for w in [bucket.primary, bucket.secondary].compactMap({ $0 }) {
            guard (0...100).contains(w.usedPercent) else { throw Failure.response }
            let value = PlanLimit(remaining: (100 - w.usedPercent) / 100,
                                  reset: w.resetsAt.map(Date.init(timeIntervalSince1970:)))
            switch w.windowDurationMins {
            case 300: five = value
            case 10080: weekly = value
            default: continue // Never label the first window as 5h based on its position.
            }
        }
        guard five != nil || weekly != nil else { throw Failure.response }
        return [PlanRow(id: .codex, fiveHours: five, week: weekly, updated: now)]
    }

    private struct AgyReply: Decodable {
        struct Bucket: Decodable {
            let id: String?
            let window: String
            let remaining_fraction: Double?
            let reset_time: String?
        }
        struct Group: Decodable { let name: String; let buckets: [Bucket] }
        struct Usage: Decodable { let groups: [Group] }
        struct Command: Decodable { let data: Usage }
        let command: Command
    }
    static func antigravity(_ data: Data, now: Date = Date()) throws -> [PlanRow] {
        let usage = try JSONDecoder().decode(AgyReply.self, from: data).command.data
        let iso = ISO8601DateFormatter()
        let fractions = ISO8601DateFormatter()
        fractions.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var rows: [PlanRow] = []
        for group in usage.groups {
            let id: PlanGroup
            if group.buckets.contains(where: { $0.id?.hasPrefix("gemini-") == true }) ||
                group.name.localizedCaseInsensitiveContains("gemini") {
                id = .gemini
            } else if group.buckets.contains(where: { $0.id?.hasPrefix("3p-") == true }) ||
                        group.name.localizedCaseInsensitiveContains("claude") {
                id = .claudeGPT
            } else { continue }
            var five, weekly: PlanLimit?
            for bucket in group.buckets {
                guard let left = bucket.remaining_fraction else { continue }
                guard (0...1).contains(left) else { throw Failure.response }
                let reset = bucket.reset_time.flatMap { iso.date(from: $0) ?? fractions.date(from: $0) }
                let value = PlanLimit(remaining: left, reset: reset)
                switch bucket.window {
                case "weekly": weekly = value
                case "5h": five = value
                default: continue
                }
            }
            if five != nil || weekly != nil {
                guard !rows.contains(where: { $0.id == id }) else { throw Failure.response }
                rows.append(PlanRow(id: id, fiveHours: five, week: weekly, updated: now))
            }
        }
        guard !rows.isEmpty else { throw Failure.response }
        return rows
    }
}
