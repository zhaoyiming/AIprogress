import SwiftUI

struct PlanCard: View {
    let monitor: PlanMonitor
    let source: PlanSource

    var body: some View {
        let rows = monitor.snapshot.rows.filter { $0.id.source == source }
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: source == .codex ? "terminal" : "sparkles")
                    .foregroundStyle(source == .codex ? Color.teal : .indigo)
                Text(source.label).font(.headline)
                if monitor.fetching.contains(source) { ProgressView().controlSize(.mini) }
                Spacer()
                if let date = rows.first?.updated {
                    Text(date, format: .dateTime.hour().minute()).monospacedDigit()
                        .font(.caption).foregroundStyle(.secondary)
                }
                Toggle(source.label, isOn: Binding(
                    get: { monitor.enabled.contains(source) },
                    set: { monitor.enable(source, $0) }
                )).labelsHidden().toggleStyle(.switch).controlSize(.small)
            }
            if let issue = monitor.issues[source] {
                Label(rows.isEmpty ? issue : "\(issue) · 显示上次结果", systemImage: "exclamationmark.circle")
                    .font(.caption).foregroundStyle(.orange)
            }
            ForEach(rows) { row in
                HStack(spacing: 16) {
                    Text(row.id.label).font(.subheadline.weight(.medium))
                        .frame(width: 110, alignment: .leading)
                        .accessibilityLabel("\(row.id.service) · \(row.id.label)")
                    meter("5 小时", row.fiveHours)
                    meter("每周", row.week)
                }
                if row.id != rows.last?.id { Divider() }
            }
        }
        .padding(12)
        .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.quaternary, lineWidth: 0.5))
    }

    private func meter(_ title: String, _ value: PlanLimit?) -> some View {
        let color: Color = (value?.remaining ?? 1) <= 0.1 ? .red :
            (value?.remaining ?? 1) <= 0.25 ? .orange : (source == .codex ? .teal : .indigo)
        return VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).foregroundStyle(.secondary).font(.caption)
                Spacer()
                Text(value?.percent ?? "—").font(.system(.body, design: .rounded, weight: .bold))
                    .monospacedDigit().foregroundStyle(value == nil ? Color.secondary : color)
            }
            GeometryReader { geometry in
                Capsule().fill(.quaternary)
                    .overlay(alignment: .leading) {
                        if let value {
                            Capsule().fill(color).frame(width: geometry.size.width * value.remaining)
                        }
                    }
            }.frame(height: 5)
            HStack(spacing: 2) {
                if let reset = value?.reset {
                    if reset > Date() {
                        Text(reset, style: .relative)
                        Text("后重置")
                    } else { Text("等待刷新") }
                } else { Text(value == nil ? "未提供此额度" : "未提供重置时间") }
            }
            .help(value?.reset?.formatted() ?? "")
            .font(.caption2).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
    }
}
