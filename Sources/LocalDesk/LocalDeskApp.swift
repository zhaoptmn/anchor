import AppKit
import DayCore
import DeskApp
import LocalStore
import SwiftUI

@main
struct LocalDeskApp: App {
    private let boot = AppBoot()

    init() {
        let environment = ProcessInfo.processInfo.environment
        if let model = boot.model, environment["LOCALDESK_DEMO"] == "1" {
            DemoData.seed(store: model.store, today: model.today, calendar: model.calendar, now: model.now)
            model.reloadAll()
        }
        if let path = environment["LOCALDESK_SNAPSHOT"], let model = boot.model {
            if let section = environment["LOCALDESK_SECTION"], let parsed = AppSection(rawValue: section) {
                model.section = parsed
            }
            SnapshotRenderer.schedule(model: model, path: path)
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if let model = boot.model {
                    RootView()
                        .environmentObject(model)
                } else {
                    StartupErrorView(message: boot.errorMessage ?? "未知错误")
                }
            }
            .frame(minWidth: 620, minHeight: 560)
            .preferredColorScheme(boot.model?.preferences.appearance.colorScheme)
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1180, height: 780)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}

@MainActor
final class AppBoot {
    let model: AppModel?
    let errorMessage: String?

    init() {
        do {
            let clock = SystemClock()
            let calendar = AppCalendar(timeZone: TimeZone(identifier: "Asia/Shanghai") ?? .current)
            let store = try LocalStore(rootDirectory: AppPaths.dataRoot, clock: clock, calendar: calendar)
            self.model = AppModel(store: store)
            self.errorMessage = nil
        } catch {
            self.model = nil
            self.errorMessage = error.localizedDescription
        }
    }
}
