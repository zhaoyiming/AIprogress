import AppIntents
import SwiftUI
import WidgetKit

struct PlanWidget: View {
    @Environment(\.colorScheme) private var scheme
    let snapshot: PlanSnapshot
    let deepSeek: WidgetSnapshot?
    let compact: Bool
    let date: Date

    private var gap: CGFloat { compact ? 4 : 12 }
    private var labelWidth: CGFloat { compact ? 61 : 87 }
    private var stale: Bool { snapshot.stale(at: date) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: gap) {
                Text("剩余额度")
                    .frame(width: labelWidth, alignment: .leading)
                Text(compact ? "5h" : "5 小时").frame(maxWidth: .infinity)
                Text("每周").frame(maxWidth: .infinity)
            }
            .font(.system(size: compact ? 10 : 11, weight: .semibold))
            .foregroundStyle(.secondary)
            Spacer(minLength: 2)
            ForEach(snapshot.rows) { row in
                HStack(spacing: gap) {
                    label(row.id)
                    meter(row.fiveHours, group: row.id)
                    meter(row.week, group: row.id)
                }
                Spacer(minLength: 2)
            }
            if snapshot.rows.isEmpty {
                Text("请打开AIprogress检查登录")
                    .font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 2)
            }
            Divider()
            HStack(spacing: compact ? 2 : 6) {
                if let value = deepSeek?.balanceRemaining {
                    Text("DeepSeek").font(.system(size: compact ? 10 : 12, weight: .medium))
                    Text(CurrencySymbol.format(value, unit: deepSeek?.balanceUnit ?? ""))
                        .font(.system(size: compact ? 12 : 14, weight: .bold, design: .rounded))
                        .monospacedDigit().privacySensitive()
                }
                Spacer(minLength: 0)
                if stale {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                        .font(.system(size: 10)).accessibilityLabel("显示缓存，打开应用更新")
                }
                if !compact || deepSeek?.balanceRemaining == nil {
                    if let date = snapshot.oldest {
                        Text(date, format: .dateTime.hour().minute()).font(.caption2).foregroundStyle(.secondary)
                    }
                }
                Button(intent: RefreshQuotaIntent()) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                        .frame(width: 22, height: 22).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("刷新额度")
            }
            .padding(.top, 3)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.72)
    }

    private func tint(_ id: PlanGroup) -> Color {
        switch id {
        case .codex: return scheme == .dark ? .teal : Color(red: 0.01, green: 0.49, blue: 0.46)
        case .gemini: return scheme == .dark ? .cyan : Color(red: 0.04, green: 0.38, blue: 0.78)
        case .claudeGPT: return scheme == .dark ? Color(red: 0.72, green: 0.68, blue: 1) : .indigo
        }
    }

    private func label(_ id: PlanGroup) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(id.service)
                .font(.system(size: compact ? 10.5 : 12.5, weight: .semibold, design: .rounded))
            Text(id.label)
                .font(.system(size: compact ? 9.5 : 10.5, weight: .medium))
                .foregroundStyle(.secondary)
        }
        .frame(width: labelWidth, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(id.service) · \(id.label)")
    }

    @ViewBuilder
    private func meter(_ limit: PlanLimit?, group: PlanGroup) -> some View {
        if let limit {
            let color: Color = limit.remaining <= 0.1 ? .red : limit.remaining <= 0.25 ? .orange : tint(group)
            let percent = Text(limit.percent)
                .font(.system(size: compact ? 12 : 13, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(color)
            let bar = GeometryReader { geometry in
                Capsule().fill(.quaternary)
                    .overlay(alignment: .leading) {
                        Capsule().fill(color).frame(width: geometry.size.width * limit.remaining)
                    }
            }.frame(height: compact ? 3 : 4)
            VStack(spacing: 2) {
                if compact {
                    percent
                    bar
                } else {
                    HStack(spacing: 4) { bar; percent.frame(width: 39, alignment: .trailing) }
                    if let reset = limit.reset {
                        HStack(spacing: 2) {
                            if reset > date {
                                Text(reset, style: .relative)
                                Text("后重置")
                            } else { Text("待刷新") }
                        }.font(.system(size: 9.5)).foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
        } else {
            Text("—").font(.caption).foregroundStyle(.tertiary).frame(maxWidth: .infinity)
        }
    }
}
