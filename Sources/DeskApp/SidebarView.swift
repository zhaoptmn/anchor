import DayCore
import SwiftUI

struct SidebarView: View {
    @EnvironmentObject private var model: AppModel
    @AppStorage("sidebarCollapsed") private var collapsed = false
    /// Automatic icon-only layout for windows at or below the handoff's
    /// 890-point breakpoint. The user can still reopen the labels manually.
    let narrow: Bool
    @State private var narrowExpanded = false

    init(narrow: Bool = false) {
        self.narrow = narrow
    }

    private let mainSections: [AppSection] = [.home, .today, .workout, .diet, .entertainment, .review]
    private var iconOnly: Bool { narrow ? !narrowExpanded : collapsed }
    private var width: CGFloat {
        if narrow {
            return narrowExpanded ? SidebarLayout.width(collapsed: false) : SidebarLayout.autoCompactWidth
        }
        return SidebarLayout.width(collapsed: collapsed)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.horizontal, iconOnly ? 16 : 22)
                .padding(.top, 34)
                .padding(.bottom, 24)

            VStack(spacing: 3) {
                ForEach(mainSections) { section in
                    navButton(section)
                }
            }
            .padding(.horizontal, iconOnly ? 10 : 12)

            Spacer(minLength: 20)

            VStack(spacing: 3) {
                navButton(.data)
            }
            .padding(.horizontal, iconOnly ? 10 : 12)
            .padding(.bottom, 18)
        }
        .frame(width: width)
        .background(
            LinearGradient(colors: [Theme.sidebarTop, Theme.sidebarBottom],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .overlay(alignment: .trailing) {
            Rectangle().fill(Theme.subtle).frame(width: 1)
        }
        .animation(.easeInOut(duration: 0.18), value: collapsed)
        .animation(.easeInOut(duration: 0.18), value: narrowExpanded)
        .onChange(of: narrow) { _, isNarrow in
            if isNarrow { narrowExpanded = false }
        }
    }

    @ViewBuilder
    private var header: some View {
        if iconOnly {
            VStack(spacing: 10) {
                Text("锚")
                    .font(.system(size: 20, weight: .bold))
                    .foregroundStyle(Theme.accent)
                collapseButton
            }
            .frame(maxWidth: .infinity)
        } else {
            HStack(spacing: 6) {
                Text(Brand.productName)
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(.primary)
                Spacer(minLength: 6)
                collapseButton
            }
        }
    }

    private var collapseButton: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.18)) {
                if narrow {
                    narrowExpanded.toggle()
                } else {
                    collapsed.toggle()
                }
            }
        } label: {
            Image(systemName: iconOnly ? "sidebar.right" : "sidebar.left")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Theme.tertiaryText)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(iconOnly ? "展开侧栏" : "收起侧栏，只保留图标")
    }

    private func navButton(_ section: AppSection) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.18)) { model.section = section }
        } label: {
            HStack(spacing: 11) {
                Image(systemName: section.symbol)
                    .font(.system(size: 14, weight: .medium))
                    .frame(width: 19)
                if !iconOnly {
                    Text(section.title)
                        .font(.system(size: 13, weight: model.section == section ? .semibold : .regular))
                    Spacer()
                }
            }
            .foregroundStyle(model.section == section ? Theme.accent : Color.primary.opacity(0.78))
            .padding(.horizontal, iconOnly ? 9 : 12)
            .padding(.vertical, 9)
            .frame(maxWidth: .infinity, alignment: iconOnly ? .center : .leading)
            .background {
                if model.section == section {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(Theme.selectedNav)
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .stroke(Theme.accent.opacity(0.15), lineWidth: 1)
                        )
                        .shadow(color: Theme.accent.opacity(0.07), radius: 5, y: 1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(iconOnly ? section.title : "")
        .accessibilityLabel(section.title)
    }
}


enum SidebarLayout {
    static let autoCompactWidth: CGFloat = 60

    static func width(collapsed: Bool) -> CGFloat {
        collapsed ? autoCompactWidth : 180
    }
}
