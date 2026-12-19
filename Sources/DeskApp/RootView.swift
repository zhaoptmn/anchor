import AppKit
import DayCore
import SwiftUI

public struct RootView: View {
    @EnvironmentObject private var model: AppModel

    public init() {}

    public var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .bottom) {
                HStack(spacing: 0) {
                    if !(model.section == .entertainment && model.entertainmentZenMode) {
                        SidebarView(narrow: width <= 890)
                        Rectangle().fill(Theme.subtle).frame(width: 1)
                    }
                    content
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Theme.background)
                }
                .background(Theme.background)
                .ignoresSafeArea(edges: .top)
                .animation(.easeInOut(duration: 0.2), value: model.entertainmentZenMode)

                if let toast = model.toast {
                    ToastView(message: toast)
                        .padding(.bottom, 26)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                if model.section == .data, model.dataTab == .review,
                   model.reviewDetailTarget != nil {
                    ReviewDetailOverlay()
                        .transition(.opacity)
                }

                if let inspection = model.restorePreview {
                    RestoreDialog(inspection: inspection)
                        .environmentObject(model)
                        .transition(.opacity)
                }

                if let timer = model.activeTimer, timer.kind == .focus, !model.focusCollapsed {
                    FocusOverlay()
                        .ignoresSafeArea()
                }

                if model.showEntertainmentEndConfirm {
                    EntertainmentEndDialog()
                        .transition(.opacity)
                }
            }
            .environment(\.windowWidth, width)
        }
        .ignoresSafeArea(edges: .top)
        .animation(.easeInOut(duration: 0.18), value: model.toast)
        .alert("计时器正在运行", isPresented: Binding(
            get: { model.timerConflictMessage != nil },
            set: { if !$0 { model.timerConflictMessage = nil } }
        )) {
            Button("知道了", role: .cancel) { model.timerConflictMessage = nil }
        } message: {
            Text(model.timerConflictMessage ?? "")
        }
        .alert("操作没有完成", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("知道了", role: .cancel) { model.errorMessage = nil }
        } message: {
            Text(model.errorMessage ?? "")
        }
        .onAppear {
            if let message = model.storeStatusMessage {
                model.showToast(message)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.section {
        case .home: HomeView()
        case .today: TodayView()
        case .workout: WorkoutView()
        case .diet: DietView()
        case .entertainment: EntertainmentView()
        case .review: ReviewView()
        case .data: DataView()
        }
    }
}

public struct StartupErrorView: View {
    let message: String
    @State private var recoveryError: String?

    public init(message: String) { self.message = message }

    public var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "exclamationmark.triangle")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(Theme.orange)
            Text("本地数据打不开")
                .font(.system(size: 20, weight: .semibold))
            Text(message)
                .font(.system(size: 12))
                .foregroundStyle(Theme.secondaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
            if let recoveryError {
                Text(recoveryError)
                    .font(.system(size: 11))
                    .foregroundStyle(Theme.red)
            }
            Text("原有文件不会被删除。重建会把旧数据库移到 recovery 文件夹，再以空库启动。")
                .font(.system(size: 10))
                .foregroundStyle(Theme.tertiaryText)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 460)
            HStack(spacing: 10) {
                Button("重建本地数据库") {
                    if DatabaseRecovery.quarantineMainDatabase() {
                        DatabaseRecovery.relaunch()
                    } else {
                        recoveryError = "无法移动旧数据库，请手动打开数据文件夹处理。"
                    }
                }
                .buttonStyle(PrimaryButtonStyle())
                Button("打开数据文件夹") {
                    NSWorkspace.shared.open(AppPaths.dataRoot)
                }
                .buttonStyle(SecondaryButtonStyle())
                Button("退出应用") { NSApp.terminate(nil) }
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
        .padding(40)
        .frame(minWidth: 620, minHeight: 420)
    }
}

public enum DatabaseRecovery {
    /// Moves main.sqlite (plus WAL/SHM) into a timestamped recovery folder.
    /// Nothing is deleted, so a power user can still inspect what broke.
    @discardableResult
    public static func quarantineMainDatabase(root: URL = AppPaths.dataRoot) -> Bool {
        let fm = FileManager.default
        let recovery = root.appendingPathComponent("recovery", isDirectory: true)
        do {
            try fm.createDirectory(at: recovery, withIntermediateDirectories: true)
        } catch {
            return false
        }
        let stamp = DateText.compactStamp(Date(), calendar: AppCalendar(timeZone: .current))
        for suffix in ["", "-wal", "-shm"] {
            let source = root.appendingPathComponent("main.sqlite\(suffix)")
            guard fm.fileExists(atPath: source.path) else { continue }
            let destination = recovery.appendingPathComponent("corrupt-\(stamp).sqlite\(suffix)")
            do {
                try fm.moveItem(at: source, to: destination)
            } catch {
                return false
            }
        }
        return true
    }

    /// Starts a fresh instance and lets the current process exit. The new
    /// instance sees a clean database and lands on the normal empty home.
    @MainActor
    public static func relaunch() {
        let bundle = Bundle.main.bundleURL
        guard bundle.pathExtension == "app" else {
            NSApp.terminate(nil)
            return
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        process.arguments = ["-n", bundle.path]
        try? process.run()
        NSApp.terminate(nil)
    }
}

public enum AppPaths {
    /// Canonical data directory. `LOCALDESK_DATA_DIR` wins so snapshots and
    /// integration runs never touch real user data; `LOCALDESK_ROOT` remains a
    /// compatibility alias.
    public static var dataRoot: URL {
        let environment = ProcessInfo.processInfo.environment
        if let override = environment["LOCALDESK_DATA_DIR"], !override.isEmpty {
            let url = URL(fileURLWithPath: override, isDirectory: true)
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            return url
        }
        if let override = environment["LOCALDESK_ROOT"], !override.isEmpty {
            let url = URL(fileURLWithPath: override, isDirectory: true)
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            return url
        }
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let url = base.appendingPathComponent("LocalDesk", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    public static var applicationSupport: URL { dataRoot }
}
