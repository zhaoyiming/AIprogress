import AppKit
import Observation
import WidgetKit
import OSLog

@MainActor @Observable
final class PlanMonitor {
    static let interval: TimeInterval = 5 * 60
    private(set) var snapshot: PlanSnapshot
    private(set) var enabled: Set<PlanSource>
    private(set) var fetching: Set<PlanSource> = []
    private(set) var issues: [PlanSource: String] = [:]
    private(set) var writeFailed = false
    @ObservationIgnored private var lastAttempt: [PlanSource: Date] = [:]
    @ObservationIgnored private var watcher: DispatchSourceFileSystemObject?

    static func activeSources() -> Set<PlanSource> {
        Set(PlanSource.allCases.filter { UserDefaults.standard.object(forKey: $0.preference) as? Bool ?? true })
    }

    init() {
        enabled = Self.activeSources()
        snapshot = PlanSnapshot.load()
        for source in PlanSource.allCases where !enabled.contains(source) {
            snapshot.replace(source, with: [])
        }
        watchRefreshButton()
        refresh()
    }

    func enable(_ source: PlanSource, _ on: Bool) {
        UserDefaults.standard.set(on, forKey: source.preference)
        if on {
            enabled.insert(source)
            lastAttempt[source] = nil
            refresh()
        } else {
            enabled.remove(source)
            issues[source] = nil
            snapshot.replace(source, with: [])
            publish()
        }
    }

    /// Queue Codex first, publish each result independently of DeepSeek.
    func refresh(force: Bool = false) {
        for source in PlanSource.allCases where enabled.contains(source) && !fetching.contains(source) {
            if let last = lastAttempt[source], Date().timeIntervalSince(last) < (force ? 3 : Self.interval) {
                continue
            }
            lastAttempt[source] = Date()
            fetching.insert(source)
            Task {
                let result = await PlanClient.query(source)
                fetching.remove(source)
                guard enabled.contains(source) else { return }
                switch result {
                case let .success(rows):
                    snapshot.replace(source, with: rows)
                    issues[source] = nil
                case let .failure(error):
                    snapshot.replace(source, with: nil)
                    let cli = source == .codex ? "Codex" : "Antigravity"
                    switch error {
                    case .timeout: issues[source] = "查询超时"
                    case .missing: issues[source] = "未找到 \(cli) CLI"
                    default: issues[source] = "请检查 \(cli) CLI 的登录和网络"
                    }
                }
                publish()
            }
        }
    }

    private func publish() {
        do {
            try snapshot.save()
            Logger(subsystem: "io.github.zhaoyiming.AIprogress", category: "plans")
                .notice("Subscription summary saved. Rows=\(self.snapshot.rows.count, privacy: .public), errors=\(self.snapshot.failed.count, privacy: .public)")
            writeFailed = false
            WidgetCenter.shared.reloadAllTimelines()
        } catch { writeFailed = true }
    }

    // The widget writes a pulse, never a command, to the existing shared directory.
    private func watchRefreshButton() {
        guard let url = PlanSnapshot.requestURL else { return }
        let fd = open(url.path, O_CREAT | O_RDONLY | O_NOFOLLOW, 0o600)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd, eventMask: .write, queue: .main)
        source.setEventHandler { [weak self] in
            self?.refresh(force: true)
        }
        source.setCancelHandler { close(fd) }
        watcher = source
        source.resume()
    }
}
