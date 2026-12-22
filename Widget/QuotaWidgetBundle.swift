import SwiftUI
import WidgetKit

@main
struct QuotaWidgetBundle: WidgetBundle {
    init() {
        URLCache.shared = URLCache(memoryCapacity: 0, diskCapacity: 0, diskPath: nil)
    }

    var body: some Widget {
        QuotaWidget()
    }
}
