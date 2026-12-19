import AppKit
import DayCore
import LocalStore
import SwiftUI

enum DataPageMetrics {
    /// Reference inner width at the 1024 × 691 preview.
    static let contentWidth: CGFloat = 780
    static let horizontalPadding: CGFloat = 32
    static let totalWidth: CGFloat = contentWidth + horizontalPadding * 2
    /// The page grows with the window instead of leaving a one-sided gap.
    /// Beyond this width it stays centered.
    static let maximumContentWidth: CGFloat = 1024
    static let maximumPageWidth: CGFloat = maximumContentWidth + horizontalPadding * 2

    static func horizontalPadding(for windowWidth: CGFloat) -> CGFloat {
        windowWidth <= 790 ? 20 : horizontalPadding
    }

    static func contentWidth(forAvailable available: CGFloat) -> CGFloat {
        min(maximumContentWidth, max(0, available))
    }
}

struct DataView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.windowWidth) private var windowWidth

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Text("数据与设置")
                    .font(.system(size: 27, weight: .semibold))
                    .tracking(-0.35)
                Spacer()
                SegmentedControl(options: [(AppModel.DataTab.review, "数据回顾"),
                                           (AppModel.DataTab.preferences, "偏好设置")],
                                 selection: Binding(get: { model.dataTab },
                                                    set: { model.setDataTab($0) }))
                    .frame(width: 200)
            }
            .frame(maxWidth: DataPageMetrics.maximumContentWidth, alignment: .leading)
            .padding(.horizontal, DataPageMetrics.horizontalPadding(for: windowWidth))
            .padding(.top, 22)
            .padding(.bottom, 14)
            .frame(maxWidth: .infinity, alignment: .center)

            Rectangle().fill(Theme.subtle).frame(height: 1)
                .frame(maxWidth: DataPageMetrics.maximumContentWidth)
                .padding(.horizontal, DataPageMetrics.horizontalPadding(for: windowWidth))
                .frame(maxWidth: .infinity, alignment: .center)

            if model.dataTab == .review {
                ReviewPane()
            } else {
                PreferencesPane()
            }
        }
        .onAppear {
            model.loadReview()
            model.loadBackups()
        }
    }
}

// MARK: - Review

struct ReviewPane: View {
    var body: some View {
        ReviewDashboardView()
    }
}

// MARK: - Preferences

private struct PreferencesPane: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.windowWidth) private var windowWidth
    @State private var showingCategories = false

    private let rowFont = Font.system(size: 12.5)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                generalSection
                timerSection
                dataSection
                Text("本地数据只保存在这台 Mac 上，备份不会上传。")
                    .font(.system(size: 10))
                    .foregroundStyle(ReviewTheme.mid)
                    .padding(.top, -6)
            }
            .padding(.horizontal, DataPageMetrics.horizontalPadding(for: windowWidth))
            .padding(.top, 18)
            .padding(.bottom, 28)
            .frame(maxWidth: DataPageMetrics.maximumPageWidth, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .center)
        }
        .scrollIndicators(.hidden)
        .onAppear {
            model.loadBackups()
            if ProcessInfo.processInfo.environment["LOCALDESK_DEMO_RESTORE"] == "1",
               let inspection = model.backups.first(where: { $0.inspection != nil })?.inspection {
                model.restorePreview = inspection
            }
        }
        .alert("外观已更新", isPresented: $model.showAppearanceRestartAlert) {
            Button("立即重启") { model.restartApplication() }
            Button("稍后", role: .cancel) {}
        } message: {
            Text("外观设置需要重启应用后才能完全生效。现在重启吗？")
        }
        .sheet(isPresented: $showingCategories) {
            CategoryManagerSheet()
        }
    }

    private func settingsSection<Content: View>(_ title: String,
                                                subtitle: String? = nil,
                                                @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title).font(.system(size: 15, weight: .semibold)).foregroundStyle(ReviewTheme.ink)
                if let subtitle {
                    Text(subtitle).font(.system(size: 10)).foregroundStyle(ReviewTheme.mid)
                }
            }
            VStack(spacing: 0) { content() }
                .padding(.horizontal, 16)
                .background(RoundedRectangle(cornerRadius: 12).fill(ReviewTheme.soft))
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(ReviewTheme.line, lineWidth: 1))
        }
    }

    private var generalSection: some View {
        settingsSection("通用") {
            HStack {
                Text("外观").font(rowFont).foregroundStyle(ReviewTheme.ink)
                Spacer()
                SegmentedControl(options: Appearance.allCases.map { ($0, $0.text) },
                                 selection: Binding(
                    get: { model.preferences.appearance },
                    set: { model.changeAppearance($0) }
                ))
                    .frame(width: 200)
            }
            .frame(height: 48)
            RowDivider()
            Button {
                showingCategories = true
            } label: {
                HStack {
                    Text("任务分类").font(rowFont).foregroundStyle(ReviewTheme.ink)
                    Spacer()
                    Text("\(model.categories.count) 个分类")
                        .font(.system(size: 11)).foregroundStyle(ReviewTheme.mid)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9, weight: .semibold)).foregroundStyle(ReviewTheme.mid)
                }
                .frame(height: 42)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private var timerSection: some View {
        settingsSection("计时与提醒") {
            HStack {
                Text("默认专注时长").font(rowFont).foregroundStyle(ReviewTheme.ink)
                Spacer()
                Menu {
                    ForEach([15, 20, 25, 30, 45, 60], id: \.self) { value in
                        Button("\(value) 分钟") { setDefaultFocus(value) }
                    }
                } label: {
                    HStack(spacing: 7) {
                        Text("\(model.preferences.defaultFocusMinutes) 分钟")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(ReviewTheme.ink)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8, weight: .semibold))
                            .foregroundStyle(ReviewTheme.mid)
                    }
                    .padding(.horizontal, 10)
                    .frame(width: 100, height: 27)
                    .background(RoundedRectangle(cornerRadius: 6).fill(ReviewTheme.paper))
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(ReviewTheme.line, lineWidth: 1))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
            }
            .frame(height: 48)
            RowDivider()
            HStack(spacing: 10) {
                Text("结束提醒").font(rowFont).foregroundStyle(ReviewTheme.ink)
                Button("测试提醒") { model.sendTestReminder() }
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(ReviewTheme.cta)
                Spacer()
                Toggle("", isOn: Binding(
                    get: { model.preferences.reminderEnabled },
                    set: { value in
                        var updated = model.preferences
                        updated.reminderEnabled = value
                        model.savePreferences(updated)
                    }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(Color(hex: "#34C759"))
                .controlSize(.small)
            }
            .frame(height: 46)
            .help("到点停表并提醒，不会自动勾选任务")
        }
    }

    private var dataSection: some View {
        settingsSection("本地数据", subtitle: "仅保存在这台 Mac 上") {
            HStack {
                Text("自动备份").font(rowFont).foregroundStyle(ReviewTheme.ink)
                Spacer()
                Toggle("", isOn: Binding(
                    get: { model.preferences.autoBackupEnabled },
                    set: { value in
                        var updated = model.preferences
                        updated.autoBackupEnabled = value
                        model.savePreferences(updated)
                    }
                ))
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(Color(hex: "#34C759"))
                .controlSize(.small)
            }
            .frame(height: 46)
            RowDivider()
            latestBackupRow
            RowDivider()
            HStack(spacing: 8) {
                Button("立即备份") { model.createManualBackup() }
                    .buttonStyle(ReviewPillButtonStyle(kind: .secondary, height: 28))
                Button("从备份恢复") { openLatestRestore() }
                    .buttonStyle(ReviewPillButtonStyle(kind: .secondary, height: 28))
                    .contextMenu {
                        ForEach(model.backups.prefix(8)) { info in
                            Button(info.url.lastPathComponent) {
                                if let inspection = info.inspection {
                                    model.restorePreview = inspection
                                }
                            }
                            .disabled(info.inspection == nil)
                        }
                    }
                Button("导出记录") { exportRecords() }
                    .buttonStyle(ReviewPillButtonStyle(kind: .secondary, height: 28))
                Spacer()
            }
            .padding(.vertical, 11)
        }
    }

    private var latestBackupRow: some View {
        let latest = model.backups.first(where: { $0.inspection != nil })
        return HStack(spacing: 10) {
            Image(systemName: latest == nil ? "archivebox" : "checkmark.shield.fill")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(latest == nil ? ReviewTheme.mid : Color(hex: "#2EB98D"))
            VStack(alignment: .leading, spacing: 3) {
                if let latest {
                    Text("最近备份 · \(backupDateText(latest.inspection?.createdAt ?? latest.createdAt))")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(ReviewTheme.ink)
                    Text("本机资料库 / Application Support")
                        .font(.system(size: 10)).foregroundStyle(ReviewTheme.mid)
                } else {
                    Text("还没有备份")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(ReviewTheme.ink)
                    Text("点击“立即备份”创建第一份")
                        .font(.system(size: 10)).foregroundStyle(ReviewTheme.mid)
                }
            }
            Spacer()
            Button("查看位置") { model.revealDataDirectory() }
                .buttonStyle(.plain)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(ReviewTheme.cta)
        }
        .padding(.vertical, 12)
    }

    private func backupDateText(_ date: Date) -> String {
        let local = model.calendar.localDate(for: date)
        let time = DateText.time(date, calendar: model.calendar)
        return local == model.today ? "今天 \(time)" : "\(local.chineseShort) \(time)"
    }

    private func setDefaultFocus(_ value: Int) {
        var updated = model.preferences
        updated.defaultFocusMinutes = value
        updated.countdownMinutes = value
        updated.pomodoroMinutes = value
        model.savePreferences(updated)
    }

    private func openLatestRestore() {
        if let latest = model.backups.first(where: { $0.inspection != nil })?.inspection {
            model.restorePreview = latest
        } else {
            model.showToast("还没有可恢复的备份")
        }
    }

    private func exportRecords() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.prompt = "导出到这里"
        panel.message = "选择导出 CSV 的文件夹"
        if panel.runModal() == .OK, let url = panel.url {
            model.exportCSV(to: url)
        }
    }
}

private struct CategoryManagerSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var newCategory = ""
    @State private var newCategoryColor = "#5B8DEF"
    @State private var editingCategoryID: String?
    @State private var categoryName = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("任务分类").font(.system(size: 18, weight: .semibold))
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .semibold))
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(ReviewTheme.soft))
                }
                .buttonStyle(.plain)
            }
            Text("用颜色区分不同类型的任务。").font(.system(size: 11)).foregroundStyle(ReviewTheme.mid)
            ScrollView {
                VStack(spacing: 6) {
                    ForEach(model.categories) { category in
                        HStack(spacing: 8) {
                            Circle().fill(Color(hex: category.colorHex)).frame(width: 8, height: 8)
                            if editingCategoryID == category.id {
                                TextField("分类名", text: $categoryName)
                                    .textFieldStyle(.roundedBorder)
                                    .font(.system(size: 12))
                                Button("保存") {
                                    model.renameCategory(id: category.id, name: categoryName)
                                    editingCategoryID = nil
                                }
                                .buttonStyle(.plain).font(.system(size: 11)).foregroundStyle(ReviewTheme.cta)
                                Button("取消") { editingCategoryID = nil }
                                    .buttonStyle(.plain).font(.system(size: 11))
                            } else {
                                Text(category.name).font(.system(size: 12))
                                Spacer()
                                Button("改名") {
                                    categoryName = category.name
                                    editingCategoryID = category.id
                                }
                                .buttonStyle(.plain).font(.system(size: 10)).foregroundStyle(ReviewTheme.mid)
                                Button {
                                    model.deleteCategory(id: category.id)
                                } label: {
                                    Image(systemName: "trash").font(.system(size: 10))
                                        .foregroundStyle(ReviewTheme.mid)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 5)
                        RowDivider()
                    }
                }
            }
            .frame(maxHeight: 200)
            HStack(spacing: 6) {
                ColorPicker("", selection: Binding(
                    get: { Color(hex: newCategoryColor) },
                    set: { newCategoryColor = $0.hexString }
                ), supportsOpacity: false)
                    .labelsHidden()
                    .frame(width: 26)
                TextField("新分类名", text: $newCategory)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))
                Button("添加") {
                    model.addCategory(name: newCategory, colorHex: newCategoryColor)
                    newCategory = ""
                }
                .buttonStyle(.plain).font(.system(size: 11, weight: .medium)).foregroundStyle(ReviewTheme.cta)
            }
            Text("删除分类不会删除已有任务，任务会变成未分类。")
                .font(.system(size: 10)).foregroundStyle(ReviewTheme.mid)
            HStack {
                Spacer()
                Button("完成") { dismiss() }.buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(22)
        .frame(width: 420)
        .background(ReviewTheme.paper)
    }
}

private struct RestoreSheet: View {
    let inspection: BackupInspection
    let calendar: AppCalendar
    @Binding var allowPending: Bool
    let hasActiveTimer: Bool
    let onRestore: () -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Text("从备份恢复").font(.system(size: 18, weight: .semibold))
                Spacer()
                Button(action: onCancel) {
                    Image(systemName: "xmark")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(ReviewTheme.mid)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(ReviewTheme.soft))
                }
                .buttonStyle(.plain)
            }
            Text("备份 · \(backupStamp)")
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(ReviewTheme.ink)
                .padding(.top, 10)
            Text("备份完整，可恢复所选日期前的记录和设置。")
                .font(.system(size: 11))
                .foregroundStyle(ReviewTheme.mid)
                .padding(.top, 4)
            Rectangle().fill(ReviewTheme.rule).frame(height: 1).padding(.vertical, 13)
            Text("替换范围")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(ReviewTheme.ink)
            Text(hasActiveTimer
                 ? "恢复前会保留当前副本，再替换本地记录与设置。当前计时会被结束。"
                 : "恢复前会保留当前副本，再替换本地记录与设置。")
                .font(.system(size: 11))
                .foregroundStyle(ReviewTheme.mid)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 4)
            if hasActiveTimer {
                Toggle("如果正在计时，也继续恢复（当前计时会被结束）", isOn: $allowPending)
                    .font(.system(size: 10))
                    .toggleStyle(.switch)
                    .tint(Color(hex: "#34C759"))
                    .controlSize(.small)
                    .padding(.top, 8)
            }
            Text("恢复会在本机替换记录，确认后继续。")
                .font(.system(size: 10))
                .foregroundStyle(ReviewTheme.mid)
                .padding(.top, 10)
            HStack(spacing: 8) {
                Spacer()
                Button("取消", action: onCancel)
                    .buttonStyle(ReviewPillButtonStyle(kind: .secondary, height: 29))
                Button("恢复备份", action: onRestore)
                    .buttonStyle(ReviewPillButtonStyle(kind: .primary, height: 29))
            }
            .padding(.top, 16)
        }
        .padding(22)
        .frame(width: 416)
        .background(ReviewTheme.paper)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(ReviewTheme.line, lineWidth: 1))
    }

    private var backupStamp: String {
        let local = calendar.localDate(for: inspection.createdAt)
        return "\(local.chineseShort) \(DateText.time(inspection.createdAt, calendar: calendar))"
    }
}

struct RestoreDialog: View {
    @EnvironmentObject private var model: AppModel
    let inspection: BackupInspection
    @State private var allowPending = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.26)
                .ignoresSafeArea()
                .onTapGesture { model.restorePreview = nil }
            RestoreSheet(inspection: inspection, calendar: model.calendar,
                         allowPending: $allowPending,
                         hasActiveTimer: model.activeTimer != nil) {
                model.restore(inspection, allowPendingTimer: allowPending)
            } onCancel: {
                model.restorePreview = nil
            }
            .shadow(color: .black.opacity(0.18), radius: 28, y: 12)
        }
        .onExitCommand { model.restorePreview = nil }
    }
}

private struct BackupRow: View {
    let info: BackupFileInfo
    let onRestore: (BackupInspection) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: info.inspection == nil ? "exclamationmark.triangle" : "archivebox")
                .font(.system(size: 10))
                .foregroundStyle(info.inspection == nil ? Theme.orange : Theme.secondaryText)
            Text(info.url.lastPathComponent)
                .font(.system(size: 11))
                .lineLimit(1)
            Spacer()
            if let inspection = info.inspection {
                Text(inspection.summaryText)
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.tertiaryText)
                    .lineLimit(1)
                Button("恢复") { onRestore(inspection) }
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Theme.accent)
            } else if let problem = info.problem {
                Text(problem)
                    .font(.system(size: 10))
                    .foregroundStyle(Theme.red)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 6)
    }
}
