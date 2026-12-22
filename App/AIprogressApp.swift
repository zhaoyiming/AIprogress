import AppKit
import Darwin
import ServiceManagement
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // 旧版本用 SMAppService 注册过「开机自启」。删代码不会自动注销，
        // 残留项会一直挂在「系统设置 → 通用 → 登录项与扩展」里，这里顺手清掉。
        if SMAppService.mainApp.status == .enabled {
            try? SMAppService.mainApp.unregister()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        // The sandboxed extension cannot access the signed-in desktop CLIs.
        guard !PlanMonitor.activeSources().isEmpty else { return true }
        // Let AppKit finish releasing the window before trimming unused pages.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            guard !NSApplication.shared.windows.contains(where: { $0.isVisible }) else { return }
            _ = malloc_zone_pressure_relief(nil, 0)
        }
        return false
    }
}

@main
struct AIprogressApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var environment = AppEnvironment()

    init() {
        // Provider snapshots already carry a timestamp and are cached separately.
        URLCache.shared = URLCache(memoryCapacity: 0, diskCapacity: 0, diskPath: nil)
    }

    var body: some Scene {
        WindowGroup("AIprogress") {
            DashboardView()
                .environment(environment)
        }
        .windowResizability(.contentSize)
        .defaultSize(width: 520, height: 620)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}
