import AppKit
import SwiftUI

/// Fictional values for documentation. No CLI or provider access.
@main struct WidgetPreview {
  @MainActor static func main() throws {
    let now = Date()
    func limit(_ r: Double, _ h: Double) -> PlanLimit {
      PlanLimit(remaining: r, reset: h > 0 ? now.addingTimeInterval(3600 * h) : nil)
    }
    let s = PlanSnapshot(rows: [
      PlanRow(id: .codex, fiveHours: nil, week: limit(0.52, 118.2), updated: now),
      PlanRow(id: .gemini, fiveHours: limit(0.65, 2.45), week: limit(0.79, 43.5), updated: now),
      PlanRow(id: .claudeGPT, fiveHours: limit(1, 0), week: limit(1, 0), updated: now),
    ])
    let ds = WidgetSnapshot(
      id: "deepseek", vendor: "DeepSeek", planName: nil, primaryTitle: nil,
      primaryRemainingRatio: nil, primaryResetsAt: nil, balanceRemaining: 123.45,
      balanceUnit: "CNY", secondaryWindows: [], remainingDays: nil, updatedAt: now)
    let view = HStack(spacing: 16) {
      ForEach([true, false], id: \.self) { small in
        PlanWidget(snapshot: s, deepSeek: ds, compact: small, date: now)
          .environment(\.locale, Locale(identifier: "zh_CN"))
          .frame(width: small ? 128 : 312, height: small ? 138 : 132)
          .frame(width: small ? 164 : 344, height: 164)
          .background(.white, in: RoundedRectangle(cornerRadius: 23))
      }
    }.environment(\.colorScheme, .light).padding(15).background(Color(white: 0.92))
    let renderer = ImageRenderer(content: view)
    renderer.scale = 3
    let img = NSBitmapImageRep(cgImage: renderer.cgImage!)
    try img.representation(using: .png, properties: [:])!.write(
      to: URL(fileURLWithPath: CommandLine.arguments[1]))
  }
}
